# Reproduction of the paper's speed tables

Command: `cd <repository>/scripts && nice python3 tables_reproduce.py > results/tables/reproduce/report.md`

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


Result (details in report.md):

- **tab:lib**: reproduced. All 8 OpenBLAS entries and all 24 level entries of the three models, the intervals of Opus 5 and every number in the paragraph and the footnote (OpenBLAS ranges, 0.97-1.11, 0.17-0.46, the without-nrm2 values) agree within rounding. Only Opus 5 / Opus 5.5 ranges on atax,bicg,mvt,gemver (1.07-1.39 / 1.08-1.34) differ by 0.01 from the text (1.06-1.38 / 1.07-1.34). `tab:perkernel-lib`: 120 of 120 cells.
- **tab:xform**: all 182 entries (one decimal) agree. Text numbers: 22 of 24 interval numbers within 0.015; the C control over gcc -O3 gives 6.66 (paper 6.6) and the large upper bound 6.35 (6.4). Opus 5 / 5.5 / K3 intervals differ by up to 0.01 (e.g. Opus 5 large 1.01 [0.90, 1.15] against 1.00 [0.89, 1.14]). The control timings are the rebuilt sessions (gcc 14.4.1); the original control session is not available. Fixed-compiler ranges (1.07-1.37; 0.85-0.97; 0.77-0.89), sort8, gesummv, syrk/3mm statements agree; best of 20 over control: Opus 5 1.43, Kimi-K3 1.12 / 1.02, Opus 5.5 0.96 / 0.95 (paper: 0.9-1.1, Opus 5.5 would round to 1.0 or 0.95).
- **tab:perkernel**: 217 of 240 cells within rounding. 19 cells differ by 0.3-0.5% (one factor per kernel and size for all four models: the gcc -O3/-O2 baseline), and 4 histogram-small cells differ by 2-8% (paper higher; main timings give Opus 5 1.18 against 1.28). Three Opus 5 histogram programs are bimodal (median-based speed 0.92/0.48/0.70, minimum-based 1.33/0.97/0.88). The cause of the paper's value is not established. I continued because the difference is confined to one kernel-size and to baseline drift; the new tables use the main timings for every column (so these 23 entries of existing columns change; list in report.md).
- **tab:speed** (informational): top variants agree to 0.01-0.02 at the small size (Opus 5 3.53 against 3.54, MiMo 2.70 / 2.71, Kimi-K3 2.47 / 2.48, Kimi-K3.1-Pro 2.31 / 2.33); the histogram small difference accounts for about 0.3% for Opus 5. Large size agrees for the top 13 variants. Several weak variants differ at the large size (Nemotron-3-Ultra no reasoning 1.31 against 1.00, Qwen reasoning 1.25 / 1.19, DeepSeek reasoning 1.42 / 1.36, others 0.01-0.03); not resolved. The geomean is over kernels (see 7_matched/README.md); the paper's printed values are not reproduced better by a geomean over cells.
