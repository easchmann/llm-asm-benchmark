#!/usr/bin/env bash
# restarts a new-models queue lane whose tmux session died or went idle before its log says "lane ... done";
# every 10 min also prints one status line per lane. Run in tmux: tmux new-session -d -s nm_watchdog scripts/nm_watchdog.sh
cd "$(dirname "$0")/.." || exit 1
LOG=nm_lanes/watchdog.log
while :; do
    for l in nemo-A nemo-B mimo-A mimo-B kpro-A kpro-B; do
        grep -q "lane nm_lanes/$l.txt done" "nm_lanes/$l.log" 2>/dev/null && continue
        alive=0
        if tmux has-session -t "nm_queue-$l" 2>/dev/null; then
            tmux list-panes -t "nm_queue-$l" -F "#{pane_dead} #{pane_current_command}" | grep -q -v -E "^1|bash$|sh$" && alive=1
            pgrep -f "nm_queue.sh nm_lanes/$l.txt" > /dev/null && alive=1
        fi
        if [ $alive = 0 ]; then
            echo "$(date '+%m-%d %H:%M') RESTART lane $l (session gone or idle)" >> $LOG
            tmux kill-session -t "nm_queue-$l" 2>/dev/null
            tmux new-session -d -s "nm_queue-$l" -c "$PWD" "scripts/nm_queue.sh nm_lanes/$l.txt 2>&1 | tee -a nm_lanes/$l.log"
        fi
    done
    sleep 600
done
