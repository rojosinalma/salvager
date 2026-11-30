#!/usr/bin/env bash
# test.sh [spec files...]: busted in parallel Docker containers (SDD 160). No arguments: every spec.
# Jobs: one per spec file (the slow files in parts, SPLITS), one per monkey seed (MONKEY_SEEDS), perf_spec its own.
# Each job runs in its own folder under $TEST_DIR/jobs/ (links to the tree, its own .ratchet/), so what the specs
# measure never clashes; the sets are merged into $TEST_DIR/<set>.json after, and every busted output into
# $TEST_DIR/busted.txt (the ratchet counts the specs there). The jobs go into SHARDS containers, longest first by the
# last run's times (.ratchet/times.txt). Prints one line per shard, then the first failures in full. Exit 1 on any.
#   TEST_DIR (default .ratchet), SHARDS (default 12), MONKEY_SEEDS (default 101,202,303,404,505), MONKEY_STEPS,
#   IMAGE (default salvager-test), QUICK_MAX: leave out the jobs that took longer than this many seconds last time
#   (make quick; they are listed).
set -uo pipefail
cd "$(dirname "$0")/.."
SHARDS="${SHARDS:-12}"
IMAGE="${IMAGE:-salvager-test}"
SEEDS="${MONKEY_SEEDS:-101,202,303,404,505}"
R="${TEST_DIR:-.ratchet}"
TIMES=.ratchet/times.txt
mkdir -p "$R" .ratchet
rm -rf "$R/jobs" "$R/shards"
mkdir -p "$R/jobs" "$R/shards"

# Spec files split into jobs by test name (busted --filter / --filter-out, Lua patterns), so no one job is the long
# pole. Each part must run on its own: the tests of tight_spec's first block depend on the ones before them (its
# 10-refreshes test, 100 s, in four parts by window, needs the first test; the self-check test needs part 1).
# Each: "<spec file>|<job name>|<busted arguments, one per ;>".
W="--filter=keeps every view's width over 10 refreshes and after a round of its tabs %(windows"
SPLITS=(
    "spec/tight_spec.lua|tight_spec-w1|--filter=draws every window and view no wider;$W 1 of 4%);--filter=logs a window wider than its content once per view"
    "spec/tight_spec.lua|tight_spec-w2|--filter=draws every window and view no wider;$W 2 of 4%)"
    "spec/tight_spec.lua|tight_spec-w3|--filter=draws every window and view no wider;$W 3 of 4%)"
    "spec/tight_spec.lua|tight_spec-w4|--filter=draws every window and view no wider;$W 4 of 4%)"
    "spec/tight_spec.lua|tight_spec-rest|--filter-out=keeps every view's width over 10;--filter-out=logs a window wider than its content once per view"
    "spec/scenario_spec.lua|scenario_spec-a|--filter=^Journey a"
    "spec/scenario_spec.lua|scenario_spec-b|--filter=^Journey b"
    "spec/scenario_spec.lua|scenario_spec-c|--filter=^Journey c"
    "spec/scenario_spec.lua|scenario_spec-rest|--filter-out=^Journey [abc]"
)

# The jobs: "<name> <spec file> [<seed>]"; a split job's busted arguments in .ratchet/shards/<name>.args.
jobs=()
perf=0
if [ $# -gt 0 ]; then files=("$@"); else files=(spec/*_spec.lua); fi
for f in "${files[@]}"; do
    base="$(basename "$f" .lua)"
    split=0
    for sp in "${SPLITS[@]}"; do
        IFS='|' read -r sf sn sa <<< "$sp"
        if [ "$sf" = "$f" ]; then
            split=1; jobs+=("$sn $f")
            tr ';' '\n' <<< "$sa" > "$R/shards/$sn.args"
        fi
    done
    if [ $split = 1 ]; then continue; fi
    # (The draw times run alone after the rest: beside 12 busy containers they measured twice as long.)
    if [ "$base" = perf_spec ]; then perf=1; continue; fi
    if [ "$base" = monkey_spec ]; then
        for s in ${SEEDS//,/ }; do jobs+=("monkey-$s $f $s"); done
    else
        jobs+=("$base $f")
    fi
done
if [ -n "${QUICK_MAX:-}" ] && [ -f "$TIMES" ]; then
    keep=()
    for j in "${jobs[@]}"; do
        t="$(awk -v n="${j%% *}" '$1 == n { print $2 }' "$TIMES")"
        if [ -n "$t" ] && awk -v t="$t" -v m="$QUICK_MAX" 'BEGIN { exit !(t > m) }'; then
            echo "test: left out ${j%% *} (${t} s last time; make check-all runs it)"
        else keep+=("$j"); fi
    done
    jobs=("${keep[@]}")
fi
[ ${#jobs[@]} -gt 0 ] || [ $perf = 1 ] || { echo "test: no specs"; exit 0; }

# Longest first (the last run's seconds; a new job counts as its lines / 40), each to the least loaded shard.
printf '%s\n' "${jobs[@]}" | awk -v n="$SHARDS" -v out="$R/shards" -v times="$TIMES" '
    BEGIN { while ((getline l < times) > 0) { split(l, a, " "); t[a[1]] = a[2] } }
    { name[NR] = $1; line[NR] = $0
      if ($1 in t) w[NR] = t[$1] + 0.1
      else { c = 0; while ((getline x < $2) > 0) c++; close($2); w[NR] = c / 40 } }
    END {
        for (i = 1; i <= NR; i++) order[i] = i
        for (i = 1; i <= NR; i++) for (j = i + 1; j <= NR; j++) if (w[order[j]] > w[order[i]]) { k = order[i]; order[i] = order[j]; order[j] = k }
        if (n > NR) n = NR
        for (s = 1; s <= n; s++) load[s] = 0
        for (i = 1; i <= NR; i++) {
            b = 1; for (s = 2; s <= n; s++) if (load[s] < load[b]) b = s
            load[b] += w[order[i]]; print line[order[i]] >> (out "/" b ".jobs")
        }
    }'

# One shard: its jobs one after the other, each in its own folder, each with its time and exit code.
cat > "$R/shards/run.sh" <<'SH'
#!/bin/sh
# run.sh <jobs file> <test dir>: inside the test image, from /src.
jobs="$1"
dir="/src/$2"
while read -r name file seed; do
    d="$dir/jobs/$name"
    mkdir -p "$d/.ratchet"
    for e in /src/* ; do ln -s "$e" "$d/$(basename "$e")"; done
    start=$(cut -d' ' -f1 /proc/uptime | tr -d .)
    set --
    if [ -f "$dir/shards/$name.args" ]; then
        while IFS= read -r a; do set -- "$@" "$a"; done < "$dir/shards/$name.args"
    fi
    ( cd "$d" && MONKEY_SEEDS="${seed:-$MONKEY_SEEDS}" busted --lpath="./?.lua" "$@" "$file" > "$d/busted.txt" 2>&1 )
    code=$?
    end=$(cut -d' ' -f1 /proc/uptime | tr -d .)
    echo "$name $(( (end - start) * 10 )) $code" >> "$jobs.done"
done < "$jobs"
SH

start=$(date +%s%N)
for jf in "$R"/shards/*.jobs; do
    [ -f "$jf" ] || continue
    docker run --rm -u "$(id -u):$(id -g)" -e MONKEY_STEPS -e MONKEY_SEEDS -e MONKEY_LAYOUT_EVERY \
        -v "$PWD":/src "$IMAGE" sh "/src/$R/shards/run.sh" "/src/$jf" "$R" > "${jf%.jobs}.log" 2>&1 &
done
wait
if [ $perf = 1 ]; then
    echo "perf_spec spec/perf_spec.lua" > "$R/shards/0.jobs"
    docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/src "$IMAGE" sh "/src/$R/shards/run.sh" "/src/$R/shards/0.jobs" "$R" \
        > "$R/shards/0.log" 2>&1
fi
wall=$(( ($(date +%s%N) - start) / 1000000 ))

# Per shard: jobs, specs, failures, seconds. The busted outputs in one file; the times for the next run's balance.
: > "$R/busted.txt"
: > "$R/times.new"
failed=()
total_ok=0; total_bad=0
for jf in $(ls "$R"/shards/*.jobs | sort -V); do
    s="$(basename "$jf" .jobs)"
    ok=0; bad=0; ms=0; n=0
    while read -r name file seed; do
        n=$((n + 1))
        out="$R/jobs/$name/busted.txt"
        cat "$out" >> "$R/busted.txt" 2>/dev/null
        line="$(grep -a -E '[0-9]+ success' "$out" 2>/dev/null | tail -1)"
        o="$(echo "$line" | grep -o '^[0-9]*')"; o="${o:-0}"
        f="$(echo "$line" | grep -o '[0-9]* failure' | grep -o '[0-9]*')"; f="${f:-0}"
        e="$(echo "$line" | grep -o '[0-9]* error' | grep -o '[0-9]*')"; e="${e:-0}"
        done_line="$(grep "^$name " "$jf.done" 2>/dev/null | tail -1)"
        t="$(echo "$done_line" | cut -d' ' -f2)"; code="$(echo "$done_line" | cut -d' ' -f3)"
        [ -n "$t" ] && { ms=$((ms + t)); echo "$name $(awk -v t="$t" 'BEGIN { printf "%.1f", t / 1000 }')" >> "$R/times.new"; }
        ok=$((ok + o)); bad=$((bad + f + e))
        if [ "${code:-1}" != 0 ] || [ -z "$line" ] || [ "$o" = 0 ]; then failed+=("$name"); [ $((f + e)) -eq 0 ] && bad=$((bad + 1)); fi
    done < "$jf"
    total_ok=$((total_ok + ok)); total_bad=$((total_bad + bad))
    printf 'shard %2s: %2d jobs, %4d ok, %d failed, %5.1f s\n' "$s" "$n" "$ok" "$bad" "$(awk -v t="$ms" 'BEGIN { print t / 1000 }')"
done
# (A partial run keeps the times of the jobs it did not run.)
if [ $# -gt 0 ] || [ -n "${QUICK_MAX:-}" ]; then
    [ -f "$TIMES" ] && awk 'NR == FNR { seen[$1] = 1; print; next } !($1 in seen)' "$R/times.new" "$TIMES" > "$R/times.tmp" \
        && mv "$R/times.tmp" "$TIMES"
else
    mv "$R/times.new" "$TIMES"
fi
rm -f "$R/times.new"

# The measured sets of every job, merged into $TEST_DIR/<set>.json.
docker run --rm -u "$(id -u):$(id -g)" -e RATCHET_DIR="$R" -v "$PWD":/src "$IMAGE" lua scripts/ratchet.lua merge "$R/jobs" \
    || failed+=("merge")

for name in "${failed[@]:0:3}"; do
    echo "---- $name"
    out="$R/jobs/$name/busted.txt"
    if [ -f "$out" ]; then head -80 "$out"; else cat "$R"/shards/*.log | head -40; fi
done
[ ${#failed[@]} -gt 3 ] && echo "---- and ${#failed[@]} failed jobs in all: ${failed[*]}"
printf 'test: %d specs ok, %d failed, %d jobs in %d shards, %.1f s\n' "$total_ok" "$total_bad" "$(( ${#jobs[@]} + perf ))" \
    "$(ls "$R"/shards/*.jobs | wc -l)" "$(awk -v t="$wall" 'BEGIN { print t / 1000 }')"
[ ${#failed[@]} -eq 0 ]
