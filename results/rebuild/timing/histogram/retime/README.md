# histogram re-timed

Session 20261215T163540 (2026-12-15 16:35 JST), supercomp01a core 20, kernel 6.12.0-264.25.1.el10_3.x86_64, gcc 14.4.1-5,
clang 21.1.8; perf_run.py as in the main timings (`kernels/desc/common/check.h` as in the timing sessions,
`git show 802cea0^:kernels/desc/common/check.h`), under the timing lock. All passing histogram answers of the four timed
runs: 441 distinct programs (deduplicated by machine code), both sizes, and the histogram baselines of the same session.

Commands:

    flock $LOCK python3 scripts/perf_run_kernels.py $RUNS/desc_claude $RUNS/desc_full $RUNS/desc_thinking $RUNS/desc_viac \
        --kernels histogram --core 20 --out perf >> console.log 2>&1
    python3 scripts/histogram_retime.py . --perf results/perf > report.md

`perf_run_kernels.py` is perf_run.py with `--kernels` applied to the answer programs as well; perf_run.py alone filters only
the baselines and would time all 9,602 programs. `perf/` has the same format as results/perf.

Result (report.md): all 882 measurements ok; the drift canary (histogram large) fired 3 times (+2.1 to +4.7%), and those
blocks were re-measured.
- Large size: every program within 5% of the main timings (median ratio 1.002); the histogram cells of tab:perkernel
  agree with the main timings to 0.01.
- Small size (about 7 us per call): 70 of 441 programs differ from the main timings by more than 1.5x, in both directions,
  while the gcc -O2 reference is stable (7,237 vs 7,222 ns). The cells of tab:perkernel move by up to 14%: Claude Opus 5
  1.26 (main timings 1.18, paper 1.28), Opus 5.5 1.05 (1.22, 1.30), Kimi-K3 0.99 (0.99, 1.06), Sonnet 5.5 0.79 (0.82, 0.84).
  The small-size times of histogram answers are bimodal between processes, so the paper's values are within the spread
  between sessions and cannot be reproduced more closely.
