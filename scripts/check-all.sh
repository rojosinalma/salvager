#!/usr/bin/env bash
# check-all.sh: the full gate (SDD 160). Every spec (scripts/test.sh), luacheck and the sim's real-font check
# (SIM_TOOL/check.sh) at once, then the ratchet. Ends with one result line, also in .ratchet/last-check.txt with the
# commit, the hash of the files checked and the time; the full log in .ratchet/check-all.log; what is reported only
# (widths, gaps, timings) in .ratchet/report.txt. Exit 1 on the first failure (the gate).
# Green: the baselines move to the new numbers on their own (spec/ratchet.json, the sim's ratchet.json).
set -uo pipefail
cd "$(dirname "$0")/.."
R=.ratchet
mkdir -p "$R"
LOG="$R/check-all.log"
# (One at a time: two would share .ratchet/ and the sim's output folder. A second one waits.)
exec 9>"$R/check-all.lock"; flock 9
SIM_TOOL="${SIM_TOOL:-$PWD/.agents/tools/wow-ui-sim}"
RUN=(docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/src salvager-test)
version="$(grep '^## Version:' Salvager/Salvager.toc | tr -d '\r' | awk '{ print $3 }')"
start=$(date +%s)
: > "$LOG"

# The checked files: every tracked and new file but the ratchet's baseline (it moves after a green run), so the
# release can tell that a commit holds what was checked.
content() {
    { git ls-files; git ls-files --others --exclude-standard; } | sort -u | grep -v -x 'spec/ratchet.json' \
        | while read -r f; do [ -f "$f" ] && sha256sum "$f"; done | sha256sum | cut -c1-16
}
hash="$(content)"
commit="$(git rev-parse HEAD)"
dirty=""; [ -n "$(git status --porcelain --untracked-files=normal | grep -v ' spec/ratchet.json$')" ] && dirty=" (uncommitted changes)"

scripts/test.sh > "$R/test.log" 2>&1 &
test_pid=$!
"${RUN[@]}" luacheck -q Salvager spec scripts/ratchet.lua > "$R/luacheck.txt" 2>&1 &
lint_pid=$!
sim=0
if [ -x "$SIM_TOOL/check.sh" ]; then
    SIM_SRC="$PWD/Salvager" "$SIM_TOOL/check.sh" > "$R/sim.log" 2>&1 &
    sim_pid=$!; sim=1
fi
wait $test_pid; test_status=$?
wait $lint_pid; lint_status=$?
sim_status=0; [ $sim = 1 ] && { wait $sim_pid; sim_status=$?; }
ratchet_out="$("${RUN[@]}" lua scripts/ratchet.lua check 2>&1)"; ratchet_status=$?
{ echo "== test"; cat "$R/test.log"; echo "== luacheck"; cat "$R/luacheck.txt"; echo "== sim"; cat "$R/sim.log" 2>/dev/null
  echo "== ratchet"; echo "$ratchet_out"; } >> "$LOG"

# The parts of the line.
tline="$(grep '^test: ' "$R/test.log" | tail -1)"
specs="$(echo "$tline" | grep -o '^test: [0-9]*' | grep -o '[0-9]*')"
nfail="$(echo "$tline" | grep -o '[0-9]* failed' | grep -o '[0-9]*')"
warn="$(sed 's/\x1b\[[0-9;]*m//g' "$R/luacheck.txt" | grep -o 'Total: [0-9]* warning' | grep -o '[0-9]*')"
sline="$(grep '^sim-views ' "$R/sim.log" 2>/dev/null | tail -1)"
views="$(echo "$sline" | awk '{ print $2 }')"; sprob="$(echo "$sline" | awk '{ print $4 }')"
sreported="$(echo "$sline" | awk '{ print $6 }')"
# ("width12,gap3" -> "width 12, gap 3")
pretty() { sed 's/\([a-z]\)\([0-9]\)/\1 \2/g; s/,/, /g'; }
changed="$(echo "$ratchet_out" | grep -o 'ratchet-summary changed=.*' | cut -d= -f2 | pretty)"
schanged="$(grep -o 'ratchet-summary changed=.*' "$R/sim.log" 2>/dev/null | cut -d= -f2 | pretty)"

# What is reported only, in one file.
{ echo "# $version, $(date '+%Y-%m-%d %H:%M'), $(git rev-parse --short HEAD)$dirty"
  echo "## specs: widths, gaps, timings against spec/ratchet.json"; cat "$R/ratchet-report.txt" 2>/dev/null
  if [ $sim = 1 ]; then
      echo "## sim: widths and gaps against the sim's ratchet.json"; cat .agents/tmp/sim-check/ratchet-report.txt 2>/dev/null
      echo "## sim: views wider than their content, gaps off normal"; grep 'report:' .agents/tmp/sim-check/table.txt 2>/dev/null
  fi; } > "$R/report.txt"

fail=""
if [ $test_status != 0 ]; then
    first="$(grep -a -m1 -A3 -E '^(Failure|Error) ' "$R/test.log" | head -4 | tr '\n' ' ' | cut -c1-200)"
    fail="test FAILED: ${nfail:-?} failed: ${first:-see $R/test.log}"
elif [ $lint_status != 0 ] || [ "${warn:-x}" != 0 ]; then
    fail="lint FAILED: ${warn:-?} warnings ($R/luacheck.txt)"
elif [ $sim_status != 0 ]; then
    first="$(grep -a -m1 -E 'cut|self-check|ERROR|worse than|no view' "$R/sim.log" | cut -c1-200)"
    fail="sim FAILED: ${first:-see $R/sim.log}"
elif [ $ratchet_status != 0 ]; then
    fail="ratchet FAILED: $(echo "$ratchet_out" | grep -A2 'worse than' | tail -1 | tr -s ' ' | cut -c1-200)"
fi

notes=()
[ -n "$changed" ] && [ "$changed" != none ] && notes+=("specs: $changed")
[ -n "$schanged" ] && [ "$schanged" != none ] && notes+=("sim: $schanged")
[ -n "$sreported" ] && [ "$sreported" != 0 ] && notes+=("sim: $sreported wider or gaps off")
report=""
[ ${#notes[@]} -gt 0 ] && report=" (changed $(IFS=';'; echo "${notes[*]}" | sed 's/;/; /g'), see $R/report.txt)"
simpart="sim skipped (no $SIM_TOOL/check.sh)"
[ $sim = 1 ] && simpart="sim ${views:-?} views ok"
secs=$(( $(date +%s) - start ))
if [ -z "$fail" ]; then
    line="$version: ${specs:-?} specs ok, lint ok, $simpart$report, ${secs} s"
    status=ok
    # Green: the baselines take the new numbers.
    docker run --rm -u "$(id -u):$(id -g)" -e RATCHET_QUIET=1 -v "$PWD":/src salvager-test lua scripts/ratchet.lua tighten \
        >> "$LOG" 2>&1
    if [ $sim = 1 ] && [ -f "$SIM_TOOL/ratchet.json" ]; then
        docker run --rm -u "$(id -u):$(id -g)" -e RATCHET_QUIET=1 -e RATCHET_BASE=/sim/ratchet.json -e RATCHET_DIR=/out/now \
            -v "$PWD":/src -v "$SIM_TOOL":/sim -v "$PWD/.agents/tmp/sim-check":/out salvager-test \
            lua scripts/ratchet.lua tighten >> "$LOG" 2>&1
    fi
    git diff --quiet -- spec/ratchet.json || line="$line; spec/ratchet.json moved: commit it"
else
    line="$version: $fail, ${secs} s"
    status=fail
fi
printf '%s\nstatus=%s\ncommit=%s\ncontent=%s\ndirty=%s\ndate=%s\nlog=%s\n' "$line" "$status" "$commit" "$hash" \
    "${dirty:+yes}" "$(date -Iseconds)" "$PWD/$LOG" > "$R/last-check.txt"
echo "$line"
[ $status = ok ]
