#!/bin/bash
cd <repository>
flock $LOCK python3 scripts/counters_measure.py --sel results/rebuild/timing/counters/selection.json --out results/rebuild/timing/layout/linked --reps 2 --core 20 --no-pad > results/rebuild/timing/layout/linked.console 2>&1
flock $LOCK python3 scripts/counters_measure.py --sel results/rebuild/timing/counters/selection.json --out results/rebuild/timing/layout/padded --reps 2 --core 20 > results/rebuild/timing/layout/padded.console 2>&1
