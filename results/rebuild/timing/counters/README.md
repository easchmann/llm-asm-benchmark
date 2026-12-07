# Hardware counters (app:counters, tab:counters-o3)

Session in `perf/run.log` (2026-12-04 13:04-13:3x JST), supercomp01a core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc 14.4.1-5,
clang 21.1.8, 2 repetitions x 3 event groups x 2 sizes, random order, 60 s warm-up, linked with entry point padded to the
perf_run.py address mod 64. (A first start crashed in the warm-up because it used all 43 kernels; fixed in
counters_measure.py to warm up with the selected kernels; no measurements were taken by that start.)

Commands (worktree <repository>):

    python3 -I scripts/counters_select.py --perf results/perf --lib results/perf_lib --out selection.json > existing_counters.md
    flock $LOCK python3 scripts/counters_measure.py --sel selection.json --out perf --reps 2 --core 20
    python3 -I scripts/counters_analyze.py --perf perf --sel selection.json --tex tables.tex > counters.md
    python3 scripts/counters_compare.py tables.tex <paper>/sections/appendix.tex > comparison.md

Selection: 4 models x 8 kernels x (best, median) + baselines = 103 entries (96 distinct programs), from the main timings and the
run records of ~/llm-asm-claude and ~/llm-asm-newmodels. The selection uses only the main runs' pass status (the script
reads no strict-endpoint result), so it did not wait for results/rebuild/correctness/strict. All stripped-object hashes matched the selection.

## Result (comparison.md)
All 55 rows of tab:counters-o3 are reproduced. Median relative difference per column: speed 0.3% (max 3.1%), instructions 0.0%
(max 0.0%), IPC 0.5% (4.7%), L1D miss 0.0% (4.9%), L2 miss 0.3% (2.2%). Larger differences only in branch misses of
near-zero values (5 cells >10%, up to 51%, gemm clang), L3 misses (2 cells, up to 37%) and DRAM bytes (12 cells 10-21%, median 1.8%).
Text of the paper: instruction factor of the fastest answers vs gcc -O3 at the large size 3.1-6.3x (here 3.13-6.25x),
IPC factor 1.0-1.4x (here 0.98-1.41x) - consistent.
