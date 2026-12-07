# Choice of the 13 C-control kernels

Command: `nice python3 scripts/tables_selection.py > selection.md` (worktree <repository>).

Date: 2026-12-04. Host: supercomp02a.r-ccs27.riken.jp (analysis only, nothing timed). Code: `scripts/tables_*.py`; the main timing rows validate against `kernels/desc/common/check.h` as used in the timing sessions (`git show 802cea0^:kernels/desc/common/check.h`); final attempt = last finished by `time` (`scripts/desc_repair.py`). Python run with `nice`.

Inputs (SHA-256; frozen run records: `$FREEZE_DIR/SHA256SUMS`):
- `results/perf/timings.jsonl`: 507abd302b10a7e5b58b8cbaf0a4f9ded5dc616db4ebfadc22192a23222200f9
- `results/perf/programs.jsonl`: b387d01d3559eea9bc767e797ed21d2dd9d4dd5fd26cf525b5b6c91e4bbee9f5
- `results/perf_lib/timings.jsonl`: 305226886ee7b4906f84284fda0e8074522c79791644c6b4978b5c8aa223965b
- `results/perf_lib/programs.jsonl`: 7153e0e67f053a8b61caf51a94630fbf731fda92900f4d2e7713deaf8dac3013
- `results/rebuild/timing/untimed/perf/timings.jsonl`: 5502d89e4390120f9ecbd4f44666cbc11444694f225dc3d2b6503a0c11f9d307
- `results/rebuild/timing/untimed/perf/programs.jsonl`: a427f73567256ac6cfbce8c1358aa644d37a44626b6a9aefdb49251b29f4942e
- `results/rebuild/timing/xform/perf/timings.jsonl`: 1e8d4f0f706b6ee33953a78b8f8f2850de75ab82d807fdbc41c069466b4e0e97
- `results/rebuild/timing/xform/perf/programs.jsonl`: d3dc85ae8b6e02b6293e94cf1e720aea94468ec3f739728494aeebb4deeeff86
- `results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl`: 3f6531da5baa5d5fca836521a228ebef4bf6ca33e92936b9133ded3c9be2676e
- `<paper>/sections/05-results.tex`: f1c2bdac6b6c572b70cfcf372f889bdb318061d17cc868125cc8ac7dcf022ebc
- `<paper>/sections/appendix.tex`: 27655422ece29c9ddc794924fc1c55aa64c631c78d97271a05c52f752d092497
- `<paper>/sections/04-setup.tex`: 6348c43c06cc8c1c1361e02633218d78a9622642bc1fece37f4d16a1b29c0774
- `<paper>/sections/06-discussion.tex`: 481eed1bac8e8c60c6eba15c53d25b4f7a912c650ec79ea7acd41ff57b1fbbe9
- `<paper>/sections/01-introduction.tex`: 6faf888d82e0c9c28d7a3866014361423e40c3882334233d7596c78b5d11cf36


How they were chosen: not recorded. The commit (`dba68bb`, 2026-12-03, branch ws/ws4) only says "xform.c / xform_uj.c for 13 kernels: the models' source-level transformations"; no kernel list, rule or note exists in the worktrees, `kernels.txt` is just the list of the kernels with xform files (written by `xform_extras.py`). The paper (04-setup) says "the 13 kernels with the largest speedups".

Check (selection.md; 24 textbook kernels, per-kernel geomean speedup over gcc -O3): under every rule I tried (per model or pooled over three or five models; small, large or both sizes; geomean or max) the 13 controls contain 11 or 12 of the 13 largest-speedup kernels. Pooled over both sizes the top 13 of the old three and of all five models is the same set apart from the controls: **trmv** (5.7-6.0 small, 2.3 large for Opus) has a top-13 speedup but no control, and **gemm** (1.45 / 1.34 for Opus 5, 1.12 / 1.11 for MiMo, rank 18) has a control but not a top-13 speedup (it is probably there as the BLAS-3 reference). In the small-size ranking `lower_bound` replaces another kernel. The new models do not change this: overlap is 12 of 13 with and without them. The wording "largest speedups" is therefore correct for 12 of 13 kernels; proposed rewording in edits.md. No new C versions written.
