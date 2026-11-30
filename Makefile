DOCKER_IMAGE := salvager-test
RUN := docker run --rm -u "$$(id -u):$$(id -g)" -v "$(CURDIR)":/src $(DOCKER_IMAGE)
# (The ratchet's loosening needs its two variables inside the container.)
RUN_ENV := docker run --rm -u "$$(id -u):$$(id -g)" -e ALLOW_WORSE -e REASON -v "$(CURDIR)":/src $(DOCKER_IMAGE)
SHELL := /bin/bash
# The real-font gate (a local dev tool, not in git): wow-ui-sim with the game's fonts. SIM_TOOL may point elsewhere.
SIM_TOOL ?= $(CURDIR)/.agents/tools/wow-ui-sim

# Local settings (gitignored): INSTALL_HOST, ADDONS_DIR, CURSEFORGE_*. See .env.example.
-include .env
export

.PHONY: image test lint check ratchet ratchet-check sim-check quick check-all copy install install-gated release-ready \
	layout package release

image:
	docker build -q -t $(DOCKER_IMAGE) test/

# Every spec, in parallel containers (scripts/test.sh, SDD 158): one line per shard, then the first failures in full.
# The specs write what they measure to .ratchet/ (gitignored), each job in its own folder, merged after; busted's and
# luacheck's outputs are kept there too.
test: image
	scripts/test.sh

lint: image
	@mkdir -p .ratchet
	set -o pipefail; $(RUN) luacheck -q Salvager spec scripts/ratchet.lua 2>&1 | tee .ratchet/luacheck.txt

# The measured numbers against their baseline (spec/ratchet.json, SDD 121, 158): cut text, overlaps, fewer specs and
# luacheck warnings fail; widths, gaps and timings are a report (.ratchet/ratchet-report.txt).
ratchet-check: image
	$(RUN) lua scripts/ratchet.lua check

check: test lint ratchet-check

# Moves the baseline: widths, gaps and timings to the new numbers, the gating ones to the better only (check-all does
# this on its own after a green run). A worse gating number on purpose:
#   make ratchet ALLOW_WORSE='layout%-typical:ledger/.*:cut' REASON="why"   (Lua patterns, comma separated)
ratchet: test lint
	$(RUN_ENV) lua scripts/ratchet.lua tighten

# Every window and view drawn with the game's fonts (wow-ui-sim, glass mounted): bloat, gaps, cut texts, and the
# sim's own ratchet. Skipped where the tool is not there (it is not in git).
sim-check:
	@if [ -x "$(SIM_TOOL)/check.sh" ]; then SIM_SRC="$(CURDIR)/Salvager" "$(SIM_TOOL)/check.sh"; \
	else echo "sim-check: skipped, $(SIM_TOOL)/check.sh not here (a local dev tool, not in git)"; fi

# luacheck and the specs of what changed since the branch base (QUICK_BASE, default main), under 30 s.
quick: image
	scripts/quick.sh

# The full gate (SDD 158): every spec, luacheck and sim-check at once, then the ratchet. One result line, also in
# .ratchet/last-check.txt (with the commit); green moves the baselines. Exit code = the gate.
check-all: image
	SIM_TOOL="$(SIM_TOOL)" scripts/check-all.sh

# Replaces the addon folder on the gaming PC (Windows OpenSSH). Reload the game UI after (/reload).
copy:
	@if [ -z "$(INSTALL_HOST)" ] || [ -z "$(ADDONS_DIR)" ]; then echo "install: set INSTALL_HOST and ADDONS_DIR in .env"; exit 1; fi
	ssh -o RequestTTY=no $(INSTALL_HOST) 'if (Test-Path "$(ADDONS_DIR)/Salvager") { Remove-Item -Recurse -Force "$(ADDONS_DIR)/Salvager" }'
	scp -q -r Salvager "$(INSTALL_HOST):$(ADDONS_DIR)/"
	ssh -o RequestTTY=no $(INSTALL_HOST) 'Get-ChildItem "$(ADDONS_DIR)/Salvager" | Select-Object -ExpandProperty Name'
	@want=$$(grep '^## Version:' Salvager/Salvager.toc | tr -d '\r'); \
	got=$$(ssh -o RequestTTY=no $(INSTALL_HOST) 'Select-String -Path "$(ADDONS_DIR)/Salvager/Salvager.toc" -Pattern "^## Version:" | ForEach-Object { $$_.Line }' 2>/dev/null | tr -d '\r'); \
	if [ "$$want" != "$$got" ]; then echo "install FAILED: $(INSTALL_HOST) has '$$got', expected '$$want'"; exit 1; fi; \
	echo "installed: $$got"

# Code first, test after (SDD 158): the quick gate, the copy at once, then check-all in the background.
install: quick copy
	@mkdir -p .ratchet
	@echo "check-all: running in the background; result line in $(CURDIR)/.ratchet/last-check.txt, log in $(CURDIR)/.ratchet/check-all.log"
	@echo "check-all: running since $$(date '+%H:%M:%S') (pid follows)" > .ratchet/last-check.txt
	@SIM_TOOL="$(SIM_TOOL)" setsid nohup scripts/check-all.sh > .ratchet/check-all.out 2>&1 < /dev/null & echo "check-all: pid $$!"

# The old way: the full gate first, the copy only when it is green.
install-gated: check-all
	$(MAKE) --no-print-directory copy

# A release needs a green check-all of the same commit (.ratchet/last-check.txt) and a clean tree.
release-ready:
	@f=.ratchet/last-check.txt; [ -f $$f ] || { echo "release: no check-all result; run make check-all"; exit 1; }; \
	head -1 $$f; \
	grep -qx 'status=ok' $$f || { echo "release: the last check-all is not green"; exit 1; }; \
	[ -z "$$(git status --porcelain)" ] || { echo "release: uncommitted changes; commit first"; exit 1; }; \
	want=$$(grep '^content=' $$f | cut -d= -f2); \
	got=$$({ git ls-files; git ls-files --others --exclude-standard; } | sort -u | grep -v -x 'spec/ratchet.json' \
		| while read -r x; do [ -f "$$x" ] && sha256sum "$$x"; done | sha256sum | cut -c1-16); \
	[ "$$want" = "$$got" ] || { echo "release: HEAD $$(git rev-parse --short HEAD) is not what check-all checked ($$(grep '^commit=' $$f | cut -c8-15)); run make check-all"; exit 1; }; \
	echo "release: check-all green for this commit"

# Draws each window of the layout dump (SDD 94) from the gaming PC's saved variables into .agents/tmp/layout/
# (<window>.png) and lists its layout problems. /reload the game first: the dump is written at logout and reload.
layout:
	python3 scripts/layout.py

# dist/Salvager-<version>.zip, the file CurseForge gets.
package: check
	python3 scripts/release.py package

# Uploads the zip to CurseForge and tags v<version>. RELEASE_TYPE=alpha|beta|release (default beta).
release: release-ready
	python3 scripts/release.py release
