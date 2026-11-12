#!/usr/bin/env bash
# one lane of the new-models runs: stages one after another, each through launch_full.sh (tmux sessions nm_<run>-<shard>)
# usage: scripts/nm_queue.sh <lane-file>      (run it in its own tmux session; it can be restarted any time)
# lane file: one stage per line, "<run-id> <repeats> <env assignments...> -- <shard ...>", '#' lines ignored, e.g.
#   desc_lib 5 NM_SHARDS=2 KERNEL_LIST="fft cholesky lu cg" RUN_ARGS="--retry-interrupted" -- nemo-1 nemo-2
# a stage is started (or resumed), waited for until all its sessions are idle, and resumed again while cells remain
# while the passes make progress (it moves on after PASSES=3 passes in a row that finish no cell); then the next stage
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
export RIVAULT_API_KEY=$(tr -d "\n" < ~/.rivault_key)
export SESSION_PREFIX=nm_
PASSES=${PASSES:-3}
log() { echo "$(date '+%m-%d %H:%M') $*"; }

busy() {   # number of this stage's sessions that still run something
    local run=$1; shift
    local n=0
    for s in "$@"; do
        tmux has-session -t "nm_$run-$s" 2>/dev/null || continue
        tmux list-panes -t "nm_$run-$s" -F "#{pane_current_command}" | grep -q -v -x -E "bash|sh|zsh" && n=$((n + 1))
    done
    echo $n
}

stage() {   # run launch_full.sh with the stage's env assignments
    local envs=$1; shift
    ( [ -z "$envs" ] || eval "export $envs"; scripts/launch_full.sh "$@" ) < /dev/null
}

mapfile -t STAGES < <(grep -v -E '^\s*(#|$)' "$1")
for line in "${STAGES[@]}"; do
    head=${line%% -- *}
    shards=${line#* -- }
    read -r run repeats envs <<< "$head"
    stale=0
    prev=-1
    while :; do
        left=$(stage "$envs REMAINING=1" "$run" "$repeats" $shards | tail -n 1)
        log "$run [$shards]: $left cells left"
        [ "$left" = 0 ] && break
        if [ "$left" = "$prev" ]; then
            stale=$((stale + 1))
            [ "$stale" -ge "$PASSES" ] && { log "$run: $left cells left after $stale passes without progress, next stage"; break; }
        else
            stale=0
        fi
        prev=$left
        stage "$envs" "$run" "$repeats" $shards | grep -E "started|reusing|left alone"
        sleep 60
        while [ "$(busy "$run" $shards)" -gt 0 ]; do sleep 120; done
    done
done
log "lane $1 done"
