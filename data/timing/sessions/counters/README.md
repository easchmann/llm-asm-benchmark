# Hardware counters

Session in `perf/run.log` (2026-12-04 13:04-13:3x JST), supercomp01a core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc 14.4.1-5,
clang 21.1.8, 2 repetitions x 3 event groups x 2 sizes, random order, 60 s warm-up, linked with entry point padded to the
perf_run.py address mod 64. (A first start crashed in the warm-up because it used all 43 kernels; fixed in
counters_measure.py to warm up with the selected kernels; no measurements were taken by that start.)

Commands:

    python3 -I scripts/time/counters_select.py --perf data/timing/textbook --lib data/timing/library --out selection.json > existing_counters.md
    flock $LOCK python3 scripts/time/counters_measure.py --sel selection.json --out perf --reps 2 --core 20
    python3 -I scripts/analyze/counters_analyze.py --perf perf --sel selection.json --summary results/timing/counters/summary.json > results/timing/counters/counters.md

Selection: 4 models x 8 kernels x (best, median) + baselines = 103 entries (96 distinct programs), from the main timings and the
run records of desc_claude and desc_full. The selection uses only the main runs' pass status (no strict-endpoint result).
All stripped-object hashes matched the selection.

## Result (counters.md)
Fastest answers against gcc -O3 at the large size: 3.13-6.25x fewer instructions, IPC factor 0.98-1.41x. MiMo-V2.6-Pro-RL
was measured in a separate session (`../counters_mimo/`); its rows here are empty.
