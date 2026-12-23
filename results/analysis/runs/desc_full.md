## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 480 | 9% [5-13] | 34% [24-44] |
| MiMo-V2.6-Pro-RL | 480 | 66% [60-72] | 98% [96-99] |
| DeepSeek-V4-Flash | 480 | 20% [14-26] | 52% [43-60] |
| Kimi-K3 | 480 | 87% [85-90] | 100% [99-100] |
| Kimi-K3.1-Pro | 480 | 98% [97-99] | 100% [100-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 21% [15-28] | 64% [57-71] |
| GLM-5.3-Flash | 480 | 32% [26-39] | 84% [79-88] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | -7 pts [-13, -2] | 2 | 13 | 9 |
| Qwen3.8-27B@reasoning-none | after repair | -12 pts [-23, +0] | 5 | 5 | 14 |
| MiMo-V2.6-Pro-RL | first try | -3 pts [-16, +9] | 7 | 7 | 10 |
| MiMo-V2.6-Pro-RL | after repair | +2 pts [+0, +7] | 2 | 22 | 0 |
| DeepSeek-V4-Flash | first try | -2 pts [-12, +8] | 7 | 10 | 7 |
| DeepSeek-V4-Flash | after repair | -8 pts [-18, +2] | 6 | 6 | 12 |
| Kimi-K3 | first try | +4 pts [-5, +14] | 10 | 6 | 8 |
| Kimi-K3 | after repair | -1 pts [-2, +0] | 0 | 23 | 1 |
| Kimi-K3.1-Pro | first try | +0 pts [-2, +2] | 1 | 22 | 1 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -8 pts [-17, +3] | 6 | 7 | 11 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | -12 pts [-23, -2] | 3 | 9 | 12 |
| GLM-5.3-Flash | first try | +10 pts [+2, +17] | 12 | 10 | 2 |
| GLM-5.3-Flash | after repair | +3 pts [-4, +11] | 9 | 9 | 6 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 11% / 42% | 10% / 32% | 10% / 30% | 4% / 31% |
| MiMo-V2.6-Pro-RL | 68% / 97% | 69% / 99% | 62% / 97% | 64% / 99% |
| DeepSeek-V4-Flash | 24% / 60% | 18% / 52% | 16% / 43% | 22% / 52% |
| Kimi-K3 | 82% / 100% | 87% / 100% | 92% / 100% | 87% / 99% |
| Kimi-K3.1-Pro | 99% / 100% | 99% / 100% | 96% / 100% | 99% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 28% / 72% | 17% / 64% | 19% / 61% | 20% / 59% |
| GLM-5.3-Flash | 29% / 83% | 29% / 85% | 30% / 80% | 39% / 87% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: small sizes pass | crash SIGSEGV | wrong: all sizes | wrong: ABI | crash SIGABRT | crash SIGILL | wrong: out-of-bounds write | link_fail | wrong: other | incomplete | wrong: input modified | crash SIGBUS | timeout | extract_fail | crash SIGFPE |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 438 | 68% | 3% | 11% | 7% | 4% | 1% | 1% | 1% | 1% | 1% | 1% | 0% | 1% | 0% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 164 | 24% | 35% | 12% | 9% | 6% | 7% | 2% | 2% | 1% | 0% | 1% | 2% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash | 384 | 48% | 9% | 16% | 5% | 8% | 2% | 5% | 2% | 4% | 1% | 0% | 0% | 0% | 0% | 0% | 0% |
| Kimi-K3 | 62 | 32% | 44% | 5% | 6% | 2% | 2% | 0% | 3% | 2% | 3% | 0% | 0% | 0% | 2% | 0% | 0% |
| Kimi-K3.1-Pro | 8 | 25% | 38% | 0% | 12% | 0% | 0% | 0% | 12% | 0% | 0% | 0% | 0% | 0% | 0% | 12% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 380 | 46% | 17% | 13% | 14% | 1% | 2% | 3% | 2% | 1% | 1% | 1% | 0% | 0% | 0% | 0% | 0% |
| GLM-5.3-Flash | 327 | 30% | 28% | 12% | 13% | 4% | 6% | 1% | 3% | 1% | 2% | 0% | 0% | 0% | 0% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|
| gemver | PolyBench | 0% / 5% | 40% / 100% | 0% / 15% | 90% / 100% | 100% / 100% | 10% / 50% | 15% / 90% |
| 2mm | PolyBench | 0% / 10% | 50% / 95% | 0% / 30% | 90% / 100% | 95% / 100% | 15% / 50% | 10% / 80% |
| heat3d | PolyBench | 0% / 5% | 65% / 100% | 0% / 15% | 90% / 100% | 95% / 100% | 5% / 55% | 15% / 85% |
| gesummv | PolyBench | 0% / 5% | 55% / 100% | 5% / 25% | 85% / 100% | 100% / 100% | 10% / 45% | 15% / 60% |
| trmm | PolyBench | 0% / 25% | 65% / 95% | 10% / 45% | 85% / 100% | 100% / 100% | 0% / 35% | 15% / 80% |
| syrk | PolyBench | 5% / 15% | 55% / 100% | 15% / 50% | 75% / 100% | 100% / 100% | 5% / 35% | 20% / 75% |
| 3mm | PolyBench | 0% / 0% | 55% / 95% | 0% / 10% | 80% / 100% | 100% / 100% | 10% / 45% | 35% / 95% |
| bicg | PolyBench | 0% / 20% | 60% / 100% | 15% / 60% | 85% / 100% | 100% / 100% | 5% / 60% | 20% / 85% |
| jacobi2d | PolyBench | 0% / 5% | 70% / 100% | 0% / 35% | 95% / 100% | 100% / 100% | 20% / 75% | 20% / 95% |
| gemm | PolyBench | 0% / 25% | 60% / 95% | 10% / 65% | 80% / 100% | 100% / 100% | 10% / 60% | 50% / 95% |
| mvt | PolyBench | 10% / 50% | 65% / 100% | 20% / 70% | 75% / 100% | 95% / 100% | 35% / 70% | 20% / 85% |
| atax | PolyBench | 0% / 50% | 75% / 100% | 20% / 60% | 95% / 100% | 100% / 100% | 5% / 60% | 35% / 70% |
| lower_bound | other | 5% / 10% | 80% / 100% | 35% / 50% | 85% / 100% | 100% / 100% | 0% / 35% | 30% / 85% |
| sort8 | other | 5% / 15% | 60% / 100% | 10% / 30% | 90% / 100% | 95% / 100% | 45% / 60% | 35% / 85% |
| prefix_sum | other | 25% / 75% | 65% / 100% | 30% / 70% | 80% / 100% | 100% / 100% | 15% / 75% | 35% / 50% |
| popcount | other | 25% / 55% | 55% / 100% | 40% / 70% | 95% / 100% | 90% / 100% | 25% / 75% | 20% / 85% |
| jacobi1d | PolyBench | 15% / 45% | 85% / 100% | 10% / 50% | 90% / 100% | 95% / 100% | 20% / 80% | 45% / 90% |
| trmv | other | 10% / 55% | 75% / 100% | 50% / 80% | 90% / 100% | 100% / 100% | 15% / 60% | 30% / 75% |
| dot | other | 5% / 50% | 60% / 90% | 45% / 55% | 85% / 95% | 100% / 100% | 45% / 85% | 30% / 80% |
| scal | other | 20% / 75% | 40% / 80% | 35% / 65% | 80% / 100% | 95% / 100% | 55% / 95% | 55% / 90% |
| spmv | other | 10% / 45% | 70% / 100% | 35% / 70% | 90% / 100% | 100% / 100% | 30% / 65% | 50% / 90% |
| nrm2 | other | 35% / 70% | 85% / 100% | 35% / 75% | 85% / 100% | 100% / 100% | 35% / 85% | 35% / 85% |
| axpy | other | 20% / 45% | 95% / 100% | 35% / 75% | 95% / 100% | 100% / 100% | 40% / 95% | 55% / 100% |
| histogram | other | 20% / 60% | 95% / 100% | 25% / 75% | 100% / 100% | 100% / 100% | 45% / 85% | 75% / 100% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | 2% / 20% (n=260) | 16% / 50% (n=220) |
| MiMo-V2.6-Pro-RL | 62% / 98% (n=260) | 71% / 97% (n=220) |
| DeepSeek-V4-Flash | 8% / 41% (n=260) | 34% / 65% (n=220) |
| Kimi-K3 | 86% / 100% (n=260) | 89% / 100% (n=220) |
| Kimi-K3.1-Pro | 98% / 100% (n=260) | 98% / 100% (n=220) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 12% / 55% (n=260) | 32% / 74% (n=220) |
| GLM-5.3-Flash | 24% / 83% (n=260) | 41% / 84% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 31 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 31 | Qwen3.8-27B@reasoning-none | operand size mismatch for `mov' |
| 30 | DeepSeek-V4-Flash | operand type mismatch for `vmovsd' |
| 23 | GLM-5.3-Flash | operand size mismatch for `mov' |
| 23 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 23 | Qwen3.8-27B@reasoning-none | incorrect register `X` used with `X` suffix |
| 18 | DeepSeek-V4-Flash | bad register name `X` |
| 18 | NVIDIA-Nemotron-3-Ultra-550B-A55B | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 18 | Qwen3.8-27B@reasoning-none | operand type mismatch for `movsd' |
| 18 | Qwen3.8-27B@reasoning-none | bad register name `X` |
| 16 | Qwen3.8-27B@reasoning-none | junk `X` after expression |
| 12 | NVIDIA-Nemotron-3-Ultra-550B-A55B | no such instruction: `X` |
| 12 | Qwen3.8-27B@reasoning-none | symbol `X` is already defined |
| 12 | Qwen3.8-27B@reasoning-none | number of operands mismatch for `mul' |
| 11 | DeepSeek-V4-Flash | expecting scale factor of 1, 2, 4, or 8: got `X` |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 163 | 0 | 3 |
| MiMo-V2.6-Pro-RL | 470 | 0 | 71 |
| DeepSeek-V4-Flash | 249 | 1 | 4 |
| Kimi-K3 | 479 | 0 | 31 |
| Kimi-K3.1-Pro | 480 | 0 | 24 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 307 | 2 | 28 |
| GLM-5.3-Flash | 402 | 16 | 37 |

