#!/usr/bin/env bash
# quick.sh: the gate of a change in progress (SDD 160), under 30 s: luacheck, and the specs of what changed against
# the branch base (QUICK_BASE, default main: git merge-base) and in the working tree:
#   1. a changed spec file;
#   2. a changed Salvager/<Module>.lua: every spec that names <Module>;
#   3. a changed spec helper (spec/<helper>.lua): every spec that requires it;
#   4. Salvager.toc, Bindings.xml or another non-Lua file of Salvager/: addon_spec.
# The jobs that took longer than QUICK_MAX s last time (default 20) are left out and listed; the monkey runs one short
# seed. No ratchet: `make check-all` runs every spec, the ratchet and the sim. Output in .ratchet/quick/.
set -uo pipefail
cd "$(dirname "$0")/.."
BASE="$(git merge-base HEAD "${QUICK_BASE:-main}" 2>/dev/null || git rev-parse HEAD)"
changed="$( { git diff --name-only "$BASE"; git ls-files --others --exclude-standard; } | sort -u)"
specs=()
add() { for s in "$@"; do [ -f "$s" ] && specs+=("$s"); done; }
while read -r f; do
    case "$f" in
        spec/*_spec.lua) add "$f" ;;
        spec/*.lua) m="$(basename "$f" .lua)"; add $(grep -l -E "spec[./]$m[\"']" spec/*_spec.lua) ;;
        Salvager/*.lua) m="$(basename "$f" .lua)"; add $(grep -l -w "$m" spec/*_spec.lua) ;;
        Salvager/*) add spec/addon_spec.lua ;;
    esac
done <<< "$changed"
mapfile -t specs < <(printf '%s\n' "${specs[@]}" | grep . | grep -v '^spec/perf_spec.lua$' | sort -u)
echo "quick: ${#specs[@]} spec files for $(grep -c . <<< "$changed") changed files since $(git rev-parse --short "$BASE")"

# (A fresh worktree has no .ratchet/ yet: the lint writes into it before the specs make it.)
mkdir -p .ratchet
docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/src "${IMAGE:-salvager-test}" luacheck -q Salvager spec scripts/ratchet.lua \
    > .ratchet/quick-lint.txt 2>&1 &
lint=$!
status=0
if [ ${#specs[@]} -gt 0 ]; then
    TEST_DIR=.ratchet/quick QUICK_MAX="${QUICK_MAX:-20}" MONKEY_SEEDS="${QUICK_SEED:-101}" MONKEY_STEPS="${QUICK_STEPS:-500}" \
        scripts/test.sh "${specs[@]}" | grep -v '^shard ' || status=1
fi
wait $lint || { cat .ratchet/quick-lint.txt; status=1; }
w="$(sed 's/\x1b\[[0-9;]*m//g' .ratchet/quick-lint.txt | grep -o 'Total: [0-9]* warning' | grep -o '[0-9]*')"
[ "${w:-1}" = 0 ] && echo "quick: lint ok" || { echo "quick: lint ${w:-?} warnings"; status=1; }
exit $status
