# Transformed-C controls (tab:xform)

Three consecutive perf_run.py sessions in one out dir (20261204T115709, T120537, T121359; 2026-12-04 ~11:57-12:2x JST),
host supercomp01a, core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc 14.4.1-5, clang 21.1.8, 60 s warm-up each, harness
as in the main timings. Each session times, at both sizes, the baselines of the 13 kernels (gcc -O2 reference, -O2 scalar,
-O3, -O3 -ffast-math, clang -O3, hand.S) and the 51 transformed-C programs (17 files xform.c / xform_uj.c x gcc -O3
-march=native, gcc -O3 -march=native -ffast-math, clang -O3 -march=native). All 51 pass the result check at both sizes.

Commands (worktree <repository>):

    python3 scripts/xform_extras.py > extras.jsonl 2> kernels.txt
    flock $LOCK python3 scripts/perf_run.py --extra-programs extras.jsonl --kernels $(cat kernels.txt) --out perf   (3 times)
    python3 scripts/xform_report.py perf > report.md

Files: `extras.jsonl`, `perf/` (timings.jsonl, programs.jsonl, run.log), `report.md` (times, agreement of the sessions with the main
sessions, the table of the paper next to this run's numbers, fastest passing assembly against the control), `console.log`.
Speeds are linked to the main timings through gcc -O2 (median over the 3 sessions) as in the paper; control = fastest of
the transformed and reference -O3 builds.

## Result
- tab:xform: 0 of 182 cells differ from the paper by more than rounding; the model O3 columns (main timings only) match too.
- gcc -O3 over gcc -O2 in these sessions against the main sessions: median ratio 1.000 (min 0.959, max 1.078, 26 pairs);
  the largest moves are the small-size gemm and trmm (see report.md), as the appendix says (about 7%).
- gcc -O3 over -O2 differs from the main sessions mainly at gemm small (4.35 main, 4.68 here, +7.6%) and trmm small (1.04 vs 1.00).
- Fastest passing assembly against the control: ratio >= 1.00 for 24 of 26 kernel-size pairs (up to 2.8x; dot 1.00,
  nrm2 large 1.11, mvt 1.03-1.05); below 1 only for gemver (0.87 small, 0.85 large).
