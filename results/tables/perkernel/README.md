# tab:perkernel with five models

Command: `cd <repository>/scripts && nice python3 tables_make.py` (writes all task folders).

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


Output: `tab_perkernel.tex` (replaces the table in appendix.tex; same caption label), `edits.md` (sentences). Columns: gcc -O3/-O2, Opus 5, Opus 5.5, MiMo-V2.6-Pro-RL, Kimi-K3, Kimi-K3.1-Pro, Sonnet 5.5 (order of tab:speed). All values recomputed from the main timings (+ untimed 9), so 23 entries of the existing columns change by 0.01-0.1 (list in 1_reproduce/report.md). No model has a kernel without a passing cell (`missing_cells.txt`). Width: 15 columns, set in `\footnotesize`, `\tabcolsep` 3pt in table*; not compiled (no LaTeX on this host), so check the fit.

Length: table +4 columns, same rows. Text edits: +13 words (edits.md).
