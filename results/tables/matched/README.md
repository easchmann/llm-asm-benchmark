# Speed against a matched reference (tab:matched)


Command: `cd <repository>/scripts && nice python3 tables_matched.py` (writes tab_matched.tex, matched.json).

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


**Aggregation of tab:speed** (desc_perf.py `section_speed`, `kernel_geomean`): per cell speedup over gcc -O3 (speed over -O2 divided by the kernel's -O3/-O2 ratio of the main timings), mean of log within a kernel, geomean across kernels; interval = bootstrap over kernels (`bootstrap`, 2,000 resamples, seed 0). The same is used here. Check: this reproduces the tab:speed values of the top variants to 0.01-0.02; a geomean over cells gives MiMo 2.711 / 2.052 and Nemotron (no reasoning) 1.235 / 1.143, which agrees with the paper no better.

Cells: kernel, level, repeat; variant cells = final attempt (by `time`) passes and has a timed program at that size (crashes at the large size leave only the large column). Opus 5 (thinking) has a timed passing program in all 480 cells at both sizes, so no cell is left out for lack of an Opus 5 value (0 of 13 small / 35 large left-out cells); the left-out cells are the variants' own passing cells without a timed program at that size. Consequence: matched variant geomean = unmatched tab:speed value (the two columns are equal); the effect of the population is entirely in Opus 5's matched geomean. Interval only for rows with at least 5 kernels (all rows: lowest are Nemotron no reasoning with 17 / 16 kernels). Paired bootstrap: same kernel resamples for both series.

Result: Opus 5 on the variants' cells runs at 3.26-3.61 (small; overall 3.53) and 1.90-2.44 (large; 2.41); the largest shift is Nemotron-3-Ultra (no reasoning), whose 65 cells are 17 kernels. Ratio variant/Opus 5: 0.20 (Haiku 4.5) to 0.86 (Opus 5 no thinking) small, 0.32 to 0.89 large. Rank order by ratio equals the order by speed for the first 13 variants (small), changes only at 14-15 and 18-19; at the large size the first six agree, then adjacent swaps, and Nemotron no reasoning moves from 14 to 9 (64 cells, 16 kernels). Weak variants' speeds are not explained by easier populations: Opus 5's matched geomean on their cells differs from its overall by -8% at most (small) against gaps of 3x.
Length: table*: 20 rows x 11 columns (about 1/3 page); text +54 words.

Revision (after the counters request): edits.md rewritten (shorter sentence; second pair inserts tab:matched after tab:perkernel).
