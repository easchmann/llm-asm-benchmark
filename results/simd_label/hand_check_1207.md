# Hand check of the 30 random programs (work/inspect_list.json, why=random), 2026-12-07

Source: work/inspect/<i>.txt (simd_inspect.py, most executed instructions of the function at the large size).

## 21 measured programs: all labels correct

| # | program | share | label | hot loop |
|---|---|---|---|---|
| 0 | prefix_sum L2 Kimi-K3.1-Pro | 0.00 | scalar | add/mov per element, scalar scan |
| 2 | 2mm L0 Kimi-K3 | 0.99 | vector | vmulpd ymm, 2x unrolled |
| 4 | atax L0 Sonnet 5 | 0.00 | scalar | mulsd/addsd |
| 6 | scal L2 Haiku 5.5 | 1.00 | vector | vmulpd ymm |
| 8 | atax L2 Opus 5.5 | 1.00 | vector | vmulpd/vaddpd ymm |
| 9 | trmv L3 GLM no reasoning | 1.00 | vector | vmulpd/vaddpd ymm |
| 11 | spmv L0 Sonnet 5.5 | 0.00 | scalar | indexed mulsd/addsd (gather not used) |
| 12 | lower_bound L2 GLM | 0.00 | scalar | binary search, integer compare/shift |
| 13 | dot L0 MiMo | 1.00 | vector | 4x vmulpd ymm |
| 15 | bicg L1 Opus 5 | 1.00 | vector | vmulpd/vaddpd ymm |
| 16 | lower_bound L2 MiMo | 0.00 | scalar | branchless binary search (cmov) |
| 17 | nrm2 L2 Sonnet 5 | 1.00 | vector | vmulpd/vaddpd ymm |
| 18 | gesummv L1 Opus 5 no thinking | 1.00 | vector | vmulpd/vaddpd ymm |
| 19 | syrk L0 Kimi-K3 | 0.00 | scalar | mulsd/addsd, column stride |
| 22 | nrm2 L1 Haiku 5.5 | 0.00 | scalar | mulsd/addsd |
| 23 | 3mm L3 GLM | 1.00 | vector | vmulpd/vaddpd ymm |
| 25 | mvt L1 GLM | 1.00 | vector | vmulpd/vaddpd ymm |
| 26 | trmv L2 MiMo | 0.00 | scalar | 8x unrolled movsd, scalar |
| 27 | bicg L1 GLM no reasoning | 1.00 | vector | vmulpd/vaddpd ymm |
| 28 | syrk L2 Opus 5.5 | 0.99 | vector | vmulpd/vaddpd ymm |
| 29 | popcount L3 MiMo | 0.92 | vector | vpsrlw/vpand/vpsubb ymm (SWAR); the pointer `add $0x40` counts as scalar, label unaffected |

## 9 programs not measured at all (packed = scalar = 0): method error

#1, 3, 5, 7, 10, 14, 20, 21, 24 (7 of them Haiku 4.5). callgrind --toggle-collect=<function> needs the symbol to be an
STT_FUNC with a size. Over all of work/counts_large.jsonl (status ok):

| symbol | counted | zero |
|---|---|---|
| .type @function and .size | 6,648 | 29 (.size placed before the label, or .type on a helper only) |
| .size missing | 0 | 368 |
| .type missing | 0 | 29 |
| both missing | 0 | 1,107 |

So 1,533 unique programs (1,552 of 8,205 cells) were never counted and enter rates.md as "not vectorised".
Per variant, unmeasured share: Haiku 4.5 thinking 99.5%, Haiku 4.5 no thinking 92.7%, MiMo no reasoning 43%,
DeepSeek reasoning 38%, Qwen reasoning 35%, DeepSeek 30%, Sonnet 5 no thinking 27%, Sonnet 5 19%, GLM 16%,
Qwen 11%, Nemotron 6.5%, Sonnet 5.5 2.3%, others <= 1.5% (Opus 5, Opus 5.5, Kimi-K3.1-Pro, Haiku 5.5: 0).
rates.md and per_kernel.md are therefore wrong for these variants (e.g. Haiku 4.5 0/0 is an artefact; 89 of its
unmeasured programs have packed arithmetic statically).

Suggested fix (no change to the answers): do not depend on the answer symbol. Collect from the driver function that
calls the kernel (or with --collect-atstart=yes) and keep only addresses inside the answer object .text range from the
link map, as simd_count.py already does for filtering. Treat collected == 0 as an error, not as scalar. Re-run only the
1,552 affected programs, check a few against the old counts of measured programs, then recompute rates.md, per_kernel.md.
