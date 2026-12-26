# Same-binary repeats and re-timing of a sample of the main timings

Session 20261204T113947 (2026-12-04 11:39-11:57 JST), host supercomp01a, core 20, kernel 6.12.0-264.21.1.el10_3.x86_64,
gcc 14.4.1-5, clang 21.1.8, microcode 0x830107c, boost on, governor performance. Harness files as in the main
timings (see ../selftest/README.md). Measurement = one process of the harness (>=21 samples, >=0.3 s, median), retried
up to 5 times if a neighbour core was busy, like perf_run.py; canary every 50 measurements; warm-up 60 s.

Command (worktree <repository>, branch rebuild-timing):

    flock $LOCK python3 scripts/time/perf_session.py repeat --out run --seed 0 \
        --repeat-programs 200 --drift-programs 50
    python3 scripts/analyze/repeat_report.py data/timing/sessions/repeat/run > results/timing/repeat/report.md

Inputs: the three main timing sets (data/timing/textbook, data/timing/application, data/timing/library of <repository>);
population = distinct passing programs timed ok at both sizes (textbook 9553, application 1895, library 922).
Sample: random.Random(0), one shuffle per stratum, strata proportional to the population (largest remainder):
200 programs = 154 / 31 / 15; 50 programs = 38 / 8 / 4 (the 50 are a prefix of the same shuffle, so they are in the 200 too,
but are timed in a separate pass). A drawn program whose rebuilt object differs from the main timings' is skipped (none was).
Pass 1 and pass 2 each time all 200 programs at both sizes in a new random order (400 measurements each), then the 50 once.

Files: `run/timings.jsonl` (rows as perf_run.py, roles repeat/drift/baseline/baseline_end/canary), `run/sample.json`,
`run/run.log`, `report.md` (generated), `session.out/err` (console).

## Result
- Same binary twice: 400 (program, size) pairs, median relative difference 0.23%, 86.0% within 1%.
  94.5% within 2%, 98.0% within 5%, max 23.8% (cholesky small). No trend between passes (+0.06%).
- Re-timing of the 50 main-timing programs: see report.md. Median |deviation| of the time 0.38% (raw), 0.50% after
  normalising by gcc -O2 of each session. Outliers: one histogram program at the small size (see ../histogram), and the
  gcc -O2 reference of spmv small (+30%), gemm small (+7%), trmm small (-8%) differs from the main sessions'.
- gcc -O2 reference objects are identical to the main runs' for all 37 kernels.
