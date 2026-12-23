## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 480 | 6% [2-10] | 22% [13-31] |
| MiMo-V2.6-Pro-RL | 480 | 89% [86-92] | 100% [99-100] |
| DeepSeek-V4-Flash | 480 | 39% [25-54] | 70% [58-82] |
| Kimi-K3 | 480 | 96% [95-98] | 100% [100-100] |
| Kimi-K3.1-Pro | 480 | 100% [99-100] | 100% [100-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 43% [33-54] | 85% [79-91] |
| GLM-5.3-Flash | 480 | 49% [38-59] | 97% [95-98] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | -4 pts [-9, +1] | 1 | 19 | 4 |
| Qwen3.8-27B@reasoning-none | after repair | -12 pts [-23, -3] | 4 | 9 | 11 |
| MiMo-V2.6-Pro-RL | first try | +3 pts [-3, +9] | 8 | 13 | 3 |
| MiMo-V2.6-Pro-RL | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| DeepSeek-V4-Flash | first try | +2 pts [-6, +9] | 6 | 13 | 5 |
| DeepSeek-V4-Flash | after repair | +4 pts [-3, +13] | 8 | 12 | 4 |
| Kimi-K3 | first try | +2 pts [-1, +6] | 4 | 19 | 1 |
| Kimi-K3 | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| Kimi-K3.1-Pro | first try | -1 pts [-2, +0] | 0 | 23 | 1 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -3 pts [-12, +5] | 6 | 10 | 8 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | -8 pts [-15, -2] | 2 | 11 | 11 |
| GLM-5.3-Flash | first try | -2 pts [-11, +7] | 4 | 13 | 7 |
| GLM-5.3-Flash | after repair | -2 pts [-7, +2] | 2 | 17 | 5 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 8% / 29% | 6% / 22% | 6% / 18% | 3% / 17% |
| MiMo-V2.6-Pro-RL | 88% / 99% | 91% / 100% | 88% / 100% | 91% / 99% |
| DeepSeek-V4-Flash | 39% / 67% | 38% / 73% | 38% / 71% | 41% / 71% |
| Kimi-K3 | 96% / 100% | 97% / 100% | 95% / 100% | 98% / 100% |
| Kimi-K3.1-Pro | 100% / 100% | 100% / 100% | 99% / 100% | 99% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 42% / 86% | 45% / 89% | 47% / 87% | 38% / 78% |
| GLM-5.3-Flash | 52% / 98% | 48% / 98% | 45% / 94% | 50% / 96% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: small sizes pass | crash SIGSEGV | wrong: all sizes | wrong: ABI | wrong: out-of-bounds write | incomplete | wrong: other | link_fail | crash SIGABRT | timeout | crash SIGILL | wrong: input modified | extract_fail |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 453 | 84% | 1% | 7% | 2% | 2% | 0% | 3% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 51 | 45% | 24% | 10% | 6% | 2% | 8% | 0% | 2% | 2% | 2% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash | 293 | 42% | 11% | 16% | 8% | 9% | 1% | 2% | 1% | 4% | 2% | 2% | 0% | 0% | 0% |
| Kimi-K3 | 17 | 53% | 6% | 0% | 18% | 0% | 12% | 0% | 0% | 0% | 0% | 0% | 6% | 0% | 6% |
| Kimi-K3.1-Pro | 2 | 0% | 0% | 100% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 274 | 67% | 9% | 6% | 11% | 0% | 3% | 1% | 2% | 0% | 0% | 0% | 1% | 0% | 0% |
| GLM-5.3-Flash | 246 | 51% | 22% | 8% | 11% | 0% | 4% | 0% | 3% | 0% | 1% | 0% | 0% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|
| gemver | PolyBench | 0% / 5% | 75% / 100% | 0% / 25% | 90% / 100% | 100% / 100% | 25% / 75% | 5% / 100% |
| syrk | PolyBench | 0% / 0% | 75% / 90% | 15% / 55% | 90% / 100% | 100% / 100% | 25% / 100% | 15% / 90% |
| 2mm | PolyBench | 0% / 0% | 75% / 100% | 0% / 15% | 95% / 100% | 100% / 100% | 20% / 40% | 35% / 90% |
| heat3d | PolyBench | 0% / 0% | 80% / 100% | 0% / 5% | 90% / 100% | 100% / 100% | 5% / 55% | 50% / 95% |
| mvt | PolyBench | 0% / 0% | 90% / 100% | 10% / 60% | 100% / 100% | 100% / 100% | 10% / 75% | 15% / 95% |
| bicg | PolyBench | 0% / 0% | 100% / 100% | 5% / 50% | 100% / 100% | 100% / 100% | 10% / 85% | 30% / 95% |
| gesummv | PolyBench | 0% / 15% | 80% / 100% | 20% / 75% | 95% / 100% | 100% / 100% | 5% / 70% | 45% / 95% |
| trmm | PolyBench | 0% / 25% | 85% / 100% | 30% / 95% | 95% / 100% | 100% / 100% | 35% / 85% | 10% / 90% |
| 3mm | PolyBench | 0% / 0% | 80% / 100% | 0% / 10% | 100% / 100% | 100% / 100% | 40% / 90% | 50% / 85% |
| trmv | other | 0% / 5% | 95% / 100% | 50% / 85% | 100% / 100% | 100% / 100% | 35% / 75% | 10% / 95% |
| atax | PolyBench | 0% / 0% | 90% / 100% | 25% / 75% | 100% / 100% | 100% / 100% | 30% / 70% | 45% / 100% |
| jacobi2d | PolyBench | 0% / 15% | 90% / 100% | 10% / 45% | 100% / 100% | 100% / 100% | 35% / 85% | 60% / 100% |
| gemm | PolyBench | 0% / 5% | 90% / 100% | 5% / 55% | 95% / 100% | 100% / 100% | 65% / 100% | 40% / 100% |
| lower_bound | other | 0% / 10% | 90% / 100% | 0% / 80% | 100% / 100% | 100% / 100% | 25% / 80% | 85% / 100% |
| nrm2 | other | 0% / 35% | 85% / 100% | 60% / 95% | 90% / 100% | 100% / 100% | 50% / 85% | 35% / 95% |
| jacobi1d | PolyBench | 0% / 5% | 100% / 100% | 30% / 90% | 90% / 100% | 100% / 100% | 75% / 100% | 50% / 100% |
| scal | other | 15% / 45% | 95% / 100% | 60% / 95% | 95% / 100% | 90% / 100% | 35% / 85% | 70% / 100% |
| dot | other | 0% / 25% | 95% / 100% | 75% / 100% | 95% / 100% | 100% / 100% | 40% / 90% | 55% / 100% |
| sort8 | other | 15% / 40% | 95% / 100% | 75% / 90% | 100% / 100% | 100% / 100% | 60% / 100% | 60% / 100% |
| axpy | other | 5% / 40% | 100% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 70% / 100% | 60% / 100% |
| spmv | other | 30% / 65% | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 70% / 90% | 75% / 95% |
| popcount | other | 15% / 50% | 95% / 100% | 90% / 90% | 100% / 100% | 100% / 100% | 85% / 100% | 80% / 100% |
| histogram | other | 20% / 60% | 90% / 100% | 90% / 100% | 95% / 100% | 100% / 100% | 85% / 100% | 90% / 100% |
| prefix_sum | other | 35% / 75% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | 0% / 5% (n=260) | 12% / 41% (n=220) |
| MiMo-V2.6-Pro-RL | 85% / 99% (n=260) | 94% / 100% (n=220) |
| DeepSeek-V4-Flash | 12% / 50% (n=260) | 71% / 94% (n=220) |
| Kimi-K3 | 95% / 100% (n=260) | 98% / 100% (n=220) |
| Kimi-K3.1-Pro | 100% / 100% (n=260) | 99% / 100% (n=220) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 29% / 79% (n=260) | 59% / 91% (n=220) |
| GLM-5.3-Flash | 35% / 95% (n=260) | 65% / 99% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 63 | Qwen3.8-27B@reasoning-none | operand size mismatch for `mov' |
| 53 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 48 | GLM-5.3-Flash | operand size mismatch for `mov' |
| 33 | Qwen3.8-27B@reasoning-none | no such instruction: `X` |
| 21 | NVIDIA-Nemotron-3-Ultra-550B-A55B | fatal error: sys/asm.h: No such file or directory |
| 20 | DeepSeek-V4-Flash | operand type mismatch for `vmovsd' |
| 17 | Qwen3.8-27B@reasoning-none | operand type mismatch for `vmovsd' |
| 14 | NVIDIA-Nemotron-3-Ultra-550B-A55B | fatal error: asm/asm.h: No such file or directory |
| 14 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 13 | NVIDIA-Nemotron-3-Ultra-550B-A55B | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 13 | Qwen3.8-27B@reasoning-none | operand size mismatch for `movq' |
| 13 | Qwen3.8-27B@reasoning-none | operand type mismatch for `vextractf128' |
| 12 | DeepSeek-V4-Flash | bad register name `X` |
| 12 | Qwen3.8-27B@reasoning-none | junk `X` after expression |
| 11 | DeepSeek-V4-Flash | symbol `X` is already defined |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 104 | 0 | 8 |
| MiMo-V2.6-Pro-RL | 478 | 0 | 22 |
| DeepSeek-V4-Flash | 338 | 1 | 18 |
| Kimi-K3 | 480 | 0 | 20 |
| Kimi-K3.1-Pro | 480 | 0 | 20 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 407 | 0 | 20 |
| GLM-5.3-Flash | 464 | 0 | 22 |

