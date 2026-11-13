#!/usr/bin/env bash
# make this worktree's run dirs complete for perf_run.py: perf_run rewrites ALL programs.jsonl rows of a run name from
# the run dir it is given, so the dir must hold every model's records AND code/, not only the new models'.
# Copies the old models' code/ (and, for desc_lib, their calls/*.jsonl) from the worktrees the existing timings were
# made from. Never overwrites (cp -n); checks that the old calls here are identical to the source.
# usage: scripts/nm_perf_prepare.sh [desc_lib]      (desc_lib only once the lib worktree's desc_lib runs have finished)
set -euo pipefail
cd "$(dirname "$0")/.."
declare -A SRC=([desc_full]=$HOME/llm-asm-benchmark [desc_thinking]=$HOME/llm-asm-controls
                [desc_viac]=$HOME/llm-asm-controls [desc_spark]=$HOME/llm-asm-spark [desc_lib]=$HOME/llm-asm-lib)
for run in ${@:-desc_full desc_thinking desc_viac desc_spark}; do
    src=${SRC[$run]}/results/$run
    if [ "$run" = desc_lib ]; then
        if tmux ls -F '#{session_name}' 2>/dev/null | grep -q '^desc_lib-'; then
            for s in $(tmux ls -F '#{session_name}' | grep '^desc_lib-'); do
                tmux list-panes -t "$s" -F '#{pane_current_command}' | grep -q -v -x -E 'bash|sh|zsh' \
                    && { echo "lib's desc_lib session $s still runs; wait until it is done"; exit 1; }
            done
        fi
        for f in "$src"/calls/*.jsonl; do
            case $(basename "$f") in nemo*|mimo*) continue ;; esac
            cp -n "$f" "results/$run/calls/"
        done
    fi
    for f in "$src"/calls/*.jsonl; do
        cmp -s "$f" "results/$run/calls/$(basename "$f")" || { echo "$run: $(basename "$f") differs from $src, stop"; exit 1; }
    done
    mkdir -p "results/$run/code"
    n0=$(ls "results/$run/code" | wc -l)
    find "$src/code" -maxdepth 1 -type f -exec cp -n -t "results/$run/code/" {} +
    echo "$run: code files $n0 -> $(ls "results/$run/code" | wc -l) (from $src)"
done

# the perf out dirs: objects of the already-timed programs (desc_perf.py reads code/obj for the SIMD profile);
# perf_lib is not in git, so it is copied whole from lib the first time (only with the desc_lib argument)
copy_obj() { mkdir -p "$2"; find "$1" -maxdepth 1 -type f -exec cp -n -t "$2" {} +; echo "$2: $(ls "$2" | wc -l) objects"; }
copy_obj "$HOME/llm-asm-perf/results/perf/code/obj" results/perf/code/obj
copy_obj "$HOME/llm-asm-spark/results/desc_spark/perf/code/obj" results/desc_spark/perf/code/obj
if [[ " $* " == *" desc_lib "* ]] && [ ! -e results/perf_lib ]; then
    cp -a "$HOME/llm-asm-lib/results/perf_lib" results/perf_lib && echo "results/perf_lib copied from lib"
fi
