#!/usr/bin/env bash
# Freeze of the paper's run records: copy results/<run>/{calls,RUN.txt} of the paper's runs into one read-only tree,
# with desc_lib merged from ~/llm-asm-lib (old models) and ~/llm-asm-newmodels (new models, GLM and Kimi-K3 reruns),
# check it (freeze_check.py), write the manifest (manifest.py), SHA256SUMS, chmod -R a-w, then touch FROZEN.
# usage: scripts/freeze.sh [target]        (default $FREEZE_DIR; refuses to run if target/FROZEN exists)
#        NO_LOCK=1 scripts/freeze.sh /tmp/x  (dry run into a scratch dir: no chmod, no FROZEN)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
T=${1:-${FREEZE_DIR:?give a target or set FREEZE_DIR}}
NM=$HOME/llm-asm-newmodels/results
LIB=$HOME/llm-asm-lib/results
RUNS="desc_full desc_claude desc_viac desc_thinking desc_spark desc_lib desc_plan desc_refplan"
[ -e "$T/FROZEN" ] && { echo "$T is frozen already"; exit 1; }
[ -e "$T/results" ] && { echo "$T/results exists: remove it first"; exit 1; }
# model runs still writing into ~/llm-asm-newmodels (other worktrees' runs do not matter)
busy=""
for p in $(pgrep -f "scripts/run_desc.py" || true); do
    [ "$(readlink /proc/$p/cwd 2>/dev/null)" = "$HOME/llm-asm-newmodels" ] && busy="$busy $p"
done
if [ -n "$busy" ]; then
    echo "run_desc.py still running in ~/llm-asm-newmodels:$busy"
    [ "${FORCE:-0}" = 1 ] || exit 1
fi
mkdir -p "$T/results"
for run in $RUNS; do
    mkdir -p "$T/results/$run/calls"
    if [ "$run" = desc_lib ]; then
        cp -p "$LIB/desc_lib/calls/"*.jsonl "$T/results/desc_lib/calls/"
        for f in "$NM/desc_lib/calls/"*.jsonl; do
            b=$(basename "$f")
            if [ -e "$T/results/desc_lib/calls/$b" ]; then
                cmp -s "$f" "$T/results/desc_lib/calls/$b" || { echo "desc_lib/$b differs between lib and new-models"; exit 1; }
            else
                cp -p "$f" "$T/results/desc_lib/calls/"
            fi
        done
        { echo "# desc_lib merged by the freeze $(date +%F): calls from $LIB/desc_lib/calls and $NM/desc_lib/calls"
          echo "# (file names unique; same-named files byte-identical). RUN.txt of ~/llm-asm-lib, then of ~/llm-asm-newmodels:"
          cat "$LIB/desc_lib/RUN.txt"; echo; echo "# ---- ~/llm-asm-newmodels/results/desc_lib/RUN.txt ----"
          cat "$NM/desc_lib/RUN.txt"; } > "$T/results/desc_lib/RUN.txt"
    else
        cp -p "$NM/$run/calls/"*.jsonl "$T/results/$run/calls/"
        cp -p "$NM/$run/RUN.txt" "$T/results/$run/RUN.txt"
    fi
done
{ echo "frozen $(date +%FT%T%z) on $(hostname)"
  echo "sources: $NM (branch $(git -C "$NM/.." branch --show-current), HEAD $(git -C "$NM/.." rev-parse --short HEAD), uncommitted shards included)"
  echo "         $LIB/desc_lib/calls (desc_lib of the old models)"
  echo "runs: $RUNS"
  echo "excluded: <run>/fallback_mimo (GLM requests answered by MiMo through a gateway fallback, not GLM data)"
  echo "manifest: manifest.csv = python3 scripts/manifest.py --results $T/results"; } > "$T/SOURCES.txt"
nice -n 10 taskset -c 48-55 python3 -I "$HERE/freeze_check.py" "$T/results" | tee "$T/freeze_check.txt"
nice -n 10 taskset -c 48-55 python3 -I "$HERE/manifest.py" --results "$T/results" --out "$T/manifest.csv"
cp -p "$HERE/manifest.py" "$HERE/freeze_check.py" "$HERE/freeze.sh" "$T/"
rm -f "$T/PENDING.txt" "$T/manifest_preliminary.csv"
(cd "$T" && find . -type f ! -name SHA256SUMS ! -name FROZEN -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
echo "$(wc -l < "$T/SHA256SUMS") files in SHA256SUMS"
[ "${NO_LOCK:-0}" = 1 ] && { echo "dry run: $T left writable, no FROZEN"; exit 0; }
chmod -R a-w "$T/results" "$T"/*.csv "$T"/*.txt "$T"/*.py "$T"/*.sh "$T/SHA256SUMS"
touch "$T/FROZEN"
chmod a-w "$T/FROZEN" "$T"
echo "frozen: $T"
