## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| MiMo-V2.6-Pro-RL | 480 | 69% [62-75] | 69% [62-75] |
| claude-haiku-4-5-20251001@thinking-on | 480 | 54% [44-66] | 54% [44-66] |
| DeepSeek-V4-Flash@reasoning-medium | 480 | 51% [38-65] | 51% [38-65] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 27% [17-37] | 27% [17-37] |
| GLM-5.3-Flash | 480 | 38% [30-47] | 38% [30-47] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| MiMo-V2.6-Pro-RL | first try | +4 pts [-4, +13] | 4 | 5 | 3 |
| MiMo-V2.6-Pro-RL | after repair | +4 pts [-4, +13] | 4 | 5 | 3 |
| claude-haiku-4-5-20251001@thinking-on | first try | +0 pts [-9, +9] | 4 | 3 | 5 |
| claude-haiku-4-5-20251001@thinking-on | after repair | +0 pts [-9, +9] | 4 | 3 | 5 |
| DeepSeek-V4-Flash@reasoning-medium | first try | +2 pts [-13, +18] | 5 | 2 | 5 |
| DeepSeek-V4-Flash@reasoning-medium | after repair | +2 pts [-13, +18] | 5 | 2 | 5 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -13 pts [-22, -3] | 2 | 3 | 7 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | -13 pts [-22, -3] | 2 | 3 | 7 |
| GLM-5.3-Flash | first try | +0 pts [-9, +10] | 5 | 2 | 5 |
| GLM-5.3-Flash | after repair | +0 pts [-9, +10] | 5 | 2 | 5 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| MiMo-V2.6-Pro-RL | 65% / 65% | 68% / 68% | 72% / 72% | 69% / 69% |
| claude-haiku-4-5-20251001@thinking-on | 56% / 56% | 57% / 57% | 49% / 49% | 56% / 56% |
| DeepSeek-V4-Flash@reasoning-medium | 54% / 54% | 47% / 47% | 48% / 48% | 56% / 56% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 33% / 33% | 25% / 25% | 28% / 28% | 20% / 20% |
| GLM-5.3-Flash | 34% / 34% | 42% / 42% | 42% / 42% | 34% / 34% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: small sizes pass | crash SIGSEGV | wrong: all sizes | wrong: ABI | crash SIGABRT | crash SIGILL | wrong: input modified | wrong: out-of-bounds write | link_fail | wrong: other | timeout | incomplete | extract_fail | crash SIGBUS |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| MiMo-V2.6-Pro-RL | 151 | 25% | 28% | 19% | 10% | 6% | 4% | 3% | 2% | 1% | 1% | 0% | 0% | 0% | 1% | 0% |
| claude-haiku-4-5-20251001@thinking-on | 219 | 47% | 5% | 8% | 21% | 14% | 1% | 0% | 2% | 0% | 1% | 1% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash@reasoning-medium | 235 | 43% | 12% | 19% | 6% | 10% | 0% | 4% | 2% | 0% | 1% | 1% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 352 | 51% | 11% | 11% | 15% | 1% | 0% | 2% | 1% | 3% | 2% | 2% | 0% | 1% | 0% | 0% |
| GLM-5.3-Flash | 297 | 29% | 28% | 18% | 12% | 2% | 6% | 0% | 2% | 2% | 1% | 0% | 1% | 0% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | MiMo-V2.6-Pro-RL | claude-haiku-4-5-20251001@thinking-on | DeepSeek-V4-Flash@reasoning-medium | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|
| 2mm | PolyBench | 60% / 60% | 35% / 35% | 25% / 25% | 10% / 10% | 18% / 18% |
| gesummv | PolyBench | 80% / 80% | 30% / 30% | 25% / 25% | 5% / 5% | 22% / 22% |
| bicg | PolyBench | 50% / 50% | 42% / 42% | 38% / 38% | 20% / 20% | 30% / 30% |
| 3mm | PolyBench | 55% / 55% | 48% / 48% | 28% / 28% | 12% / 12% | 42% / 42% |
| lower_bound | other | 57% / 57% | 25% / 25% | 70% / 70% | 10% / 10% | 32% / 32% |
| heat3d | PolyBench | 78% / 78% | 48% / 48% | 28% / 28% | 12% / 12% | 35% / 35% |
| prefix_sum | other | 65% / 65% | 75% / 75% | 40% / 40% | 20% / 20% | 30% / 30% |
| spmv | other | 78% / 78% | 48% / 48% | 78% / 78% | 38% / 38% | 38% / 38% |
| dot | other | 68% / 68% | 65% / 65% | 78% / 78% | 35% / 35% | 38% / 38% |
| jacobi1d | PolyBench | 85% / 85% | 85% / 85% | 45% / 45% | 45% / 45% | 48% / 48% |
| scal | other | 60% / 60% | 62% / 62% | 65% / 65% | 57% / 57% | 70% / 70% |
| histogram | other | 88% / 88% | 90% / 90% | 95% / 95% | 55% / 55% | 55% / 55% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| MiMo-V2.6-Pro-RL | 68% / 68% (n=240) | 69% / 69% (n=240) |
| claude-haiku-4-5-20251001@thinking-on | 48% / 48% (n=240) | 61% / 61% (n=240) |
| DeepSeek-V4-Flash@reasoning-medium | 31% / 31% (n=240) | 71% / 71% (n=240) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 18% / 18% (n=240) | 36% / 36% (n=240) |
| GLM-5.3-Flash | 32% / 32% (n=240) | 44% / 44% (n=240) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 55 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `mov' |
| 27 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 26 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 21 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `xor' |
| 20 | DeepSeek-V4-Flash@reasoning-medium | operand type mismatch for `vmovsd' |
| 18 | GLM-5.3-Flash | operand size mismatch for `mov' |
| 16 | NVIDIA-Nemotron-3-Ultra-550B-A55B | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 14 | NVIDIA-Nemotron-3-Ultra-550B-A55B | CFI instruction used without previous .cfi_startproc |
| 13 | NVIDIA-Nemotron-3-Ultra-550B-A55B | no such instruction: `X` |
| 11 | GLM-5.3-Flash | error: token "[" is not valid in preprocessor expressions |
| 10 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `test' |
| 10 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `vbroadcastsd' |
| 7 | MiMo-V2.6-Pro-RL | error: token "[" is not valid in preprocessor expressions |
| 7 | NVIDIA-Nemotron-3-Ultra-550B-A55B | junk at end of line, first unrecognized character is `X` |
| 7 | NVIDIA-Nemotron-3-Ultra-550B-A55B | error: #else without #if |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| MiMo-V2.6-Pro-RL | 329 | 0 | 56 |
| claude-haiku-4-5-20251001@thinking-on | 261 | 0 | 2 |
| DeepSeek-V4-Flash@reasoning-medium | 245 | 0 | 5 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 128 | 0 | 7 |
| GLM-5.3-Flash | 183 | 6 | 9 |

