## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-low | 471 | 8% [4-14] | 52% [45-60] |
| Qwen3.8-27B@reasoning-none | 480 | 11% [6-16] | 31% [22-40] |
| MiMo-V2.6-Pro-RL | 96 | 65% [54-75] | 100% [100-100] |
| MiMo-V2.6-Pro-RL@reasoning-none | 480 | 12% [9-15] | 68% [61-74] |
| DeepSeek-V4-Flash | 480 | 19% [12-26] | 55% [46-64] |
| DeepSeek-V4-Flash@reasoning-medium | 480 | 57% [51-64] | 97% [95-99] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 96 | 32% [21-44] | 68% [57-77] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | 480 | 3% [1-6] | 14% [8-20] |
| GLM-5.3-Flash | 96 | 32% [23-42] | 90% [81-97] |
| GLM-5.3-Flash@reasoning-none | 480 | 65% [59-70] | 96% [94-98] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-low | first try | +4 pts [-3, +11] | 6 | 14 | 4 |
| Qwen3.8-27B@reasoning-low | after repair | -0 pts [-13, +13] | 9 | 6 | 9 |
| Qwen3.8-27B@reasoning-none | first try | -2 pts [-10, +6] | 5 | 13 | 6 |
| Qwen3.8-27B@reasoning-none | after repair | -2 pts [-11, +8] | 5 | 11 | 8 |
| MiMo-V2.6-Pro-RL | first try | -4 pts [-25, +17] | 8 | 7 | 9 |
| MiMo-V2.6-Pro-RL | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| MiMo-V2.6-Pro-RL@reasoning-none | first try | -3 pts [-11, +4] | 5 | 9 | 10 |
| MiMo-V2.6-Pro-RL@reasoning-none | after repair | -12 pts [-25, +0] | 6 | 6 | 12 |
| DeepSeek-V4-Flash | first try | -1 pts [-9, +8] | 6 | 10 | 8 |
| DeepSeek-V4-Flash | after repair | -3 pts [-16, +8] | 7 | 8 | 9 |
| DeepSeek-V4-Flash@reasoning-medium | first try | +1 pts [-12, +15] | 9 | 4 | 11 |
| DeepSeek-V4-Flash@reasoning-medium | after repair | -2 pts [-7, +2] | 2 | 19 | 3 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -19 pts [-38, -2] | 3 | 10 | 11 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | -2 pts [-23, +19] | 7 | 11 | 6 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | first try | -4 pts [-11, +2] | 3 | 15 | 6 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | after repair | -7 pts [-16, +2] | 4 | 14 | 6 |
| GLM-5.3-Flash | first try | +23 pts [+0, +42] | 11 | 11 | 2 |
| GLM-5.3-Flash | after repair | +0 pts [-10, +12] | 2 | 19 | 3 |
| GLM-5.3-Flash@reasoning-none | first try | -1 pts [-13, +12] | 10 | 4 | 10 |
| GLM-5.3-Flash@reasoning-none | after repair | +2 pts [-2, +8] | 5 | 16 | 3 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-low | 8% / 55% | 8% / 44% | 8% / 55% | 10% / 53% |
| Qwen3.8-27B@reasoning-none | 12% / 31% | 12% / 35% | 10% / 28% | 10% / 29% |
| MiMo-V2.6-Pro-RL | 67% / 100% | nan% / nan% | nan% / nan% | 62% / 100% |
| MiMo-V2.6-Pro-RL@reasoning-none | 13% / 72% | 11% / 66% | 14% / 73% | 10% / 61% |
| DeepSeek-V4-Flash | 22% / 58% | 17% / 54% | 17% / 52% | 21% / 55% |
| DeepSeek-V4-Flash@reasoning-medium | 60% / 98% | 53% / 97% | 55% / 97% | 61% / 96% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 42% / 69% | nan% / nan% | nan% / nan% | 23% / 67% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | 7% / 18% | 2% / 18% | 2% / 8% | 2% / 11% |
| GLM-5.3-Flash | 21% / 90% | nan% / nan% | nan% / nan% | 44% / 90% |
| GLM-5.3-Flash@reasoning-none | 62% / 94% | 71% / 98% | 63% / 96% | 62% / 97% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | crash SIGSEGV | wrong: small sizes pass | wrong: all sizes | wrong: ABI | crash SIGILL | link_fail | wrong: out-of-bounds write | incomplete | crash SIGABRT | timeout | wrong: other | wrong: input modified | crash SIGBUS | extract_fail | crash SIGFPE |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-low | 431 | 82% | 7% | 3% | 3% | 2% | 0% | 1% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| Qwen3.8-27B@reasoning-none | 428 | 71% | 10% | 2% | 7% | 4% | 2% | 1% | 0% | 1% | 0% | 1% | 0% | 0% | 1% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 34 | 29% | 18% | 35% | 6% | 3% | 3% | 0% | 0% | 0% | 6% | 0% | 0% | 0% | 0% | 0% | 0% |
| MiMo-V2.6-Pro-RL@reasoning-none | 422 | 53% | 10% | 10% | 7% | 5% | 1% | 5% | 2% | 5% | 1% | 0% | 1% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash | 389 | 45% | 19% | 10% | 4% | 6% | 6% | 3% | 3% | 1% | 3% | 0% | 0% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash@reasoning-medium | 205 | 42% | 18% | 16% | 7% | 8% | 2% | 2% | 1% | 0% | 0% | 1% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 65 | 45% | 5% | 18% | 17% | 3% | 6% | 0% | 2% | 3% | 2% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | 464 | 65% | 11% | 5% | 5% | 1% | 4% | 4% | 2% | 2% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| GLM-5.3-Flash | 65 | 28% | 18% | 25% | 14% | 0% | 0% | 0% | 5% | 0% | 6% | 2% | 2% | 2% | 0% | 0% | 0% |
| GLM-5.3-Flash@reasoning-none | 170 | 16% | 10% | 46% | 11% | 6% | 4% | 1% | 5% | 0% | 1% | 0% | 1% | 1% | 0% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-low | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | MiMo-V2.6-Pro-RL@reasoning-none | DeepSeek-V4-Flash | DeepSeek-V4-Flash@reasoning-medium | NVIDIA-Nemotron-3-Ultra-550B-A55B | NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | GLM-5.3-Flash | GLM-5.3-Flash@reasoning-none |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | PolyBench | 0% / 42% | 0% / 0% | 50% / 100% | 10% / 60% | 5% / 40% | 30% / 95% | 0% / 50% | 0% / 0% | 25% / 100% | 50% / 100% |
| gemver | PolyBench | 0% / 21% | 0% / 5% | 75% / 100% | 10% / 50% | 5% / 25% | 35% / 85% | 0% / 50% | 0% / 0% | 25% / 100% | 45% / 100% |
| trmm | PolyBench | 0% / 40% | 0% / 20% | 50% / 100% | 0% / 20% | 15% / 50% | 60% / 90% | 0% / 0% | 5% / 5% | 0% / 50% | 35% / 95% |
| 3mm | PolyBench | 0% / 30% | 0% / 0% | 50% / 100% | 5% / 70% | 0% / 15% | 45% / 90% | 25% / 75% | 0% / 0% | 25% / 75% | 65% / 95% |
| jacobi2d | PolyBench | 5% / 50% | 5% / 15% | 50% / 100% | 0% / 60% | 0% / 45% | 35% / 100% | 75% / 100% | 0% / 5% | 25% / 100% | 75% / 100% |
| syrk | PolyBench | 0% / 30% | 0% / 15% | 25% / 100% | 15% / 55% | 10% / 40% | 40% / 90% | 0% / 50% | 5% / 5% | 50% / 100% | 65% / 100% |
| atax | PolyBench | 0% / 35% | 5% / 30% | 75% / 100% | 15% / 70% | 10% / 35% | 60% / 100% | 25% / 50% | 0% / 5% | 0% / 75% | 45% / 80% |
| bicg | PolyBench | 5% / 35% | 0% / 15% | 75% / 100% | 5% / 75% | 0% / 35% | 65% / 100% | 25% / 50% | 0% / 0% | 0% / 25% | 65% / 100% |
| mvt | PolyBench | 0% / 55% | 10% / 30% | 75% / 100% | 0% / 70% | 25% / 65% | 55% / 100% | 25% / 100% | 0% / 15% | 0% / 100% | 55% / 100% |
| heat3d | PolyBench | 20% / 47% | 0% / 5% | 75% / 100% | 15% / 55% | 10% / 35% | 30% / 100% | 0% / 50% | 0% / 0% | 50% / 100% | 65% / 100% |
| gesummv | PolyBench | 0% / 40% | 5% / 35% | 75% / 100% | 15% / 55% | 15% / 30% | 45% / 85% | 0% / 75% | 5% / 5% | 0% / 75% | 70% / 90% |
| sort8 | other | 28% / 83% | 20% / 30% | 25% / 100% | 0% / 60% | 0% / 25% | 45% / 90% | 75% / 75% | 0% / 15% | 50% / 100% | 50% / 95% |
| gemm | PolyBench | 0% / 55% | 10% / 30% | 100% / 100% | 5% / 80% | 10% / 70% | 45% / 100% | 25% / 75% | 0% / 0% | 50% / 100% | 70% / 95% |
| jacobi1d | PolyBench | 15% / 45% | 5% / 30% | 100% / 100% | 5% / 75% | 0% / 60% | 75% / 100% | 50% / 75% | 5% / 35% | 50% / 100% | 75% / 100% |
| prefix_sum | other | 15% / 70% | 45% / 90% | 50% / 100% | 20% / 75% | 20% / 60% | 45% / 100% | 25% / 75% | 0% / 15% | 50% / 100% | 60% / 90% |
| trmv | other | 0% / 30% | 0% / 45% | 75% / 100% | 20% / 65% | 50% / 85% | 65% / 100% | 25% / 75% | 0% / 0% | 50% / 100% | 70% / 90% |
| lower_bound | other | 10% / 70% | 0% / 5% | 25% / 100% | 15% / 85% | 60% / 85% | 65% / 100% | 0% / 25% | 5% / 15% | 75% / 100% | 60% / 95% |
| spmv | other | 15% / 55% | 10% / 15% | 75% / 100% | 10% / 85% | 40% / 90% | 70% / 100% | 50% / 75% | 5% / 30% | 75% / 100% | 55% / 95% |
| scal | other | 10% / 65% | 20% / 40% | 25% / 100% | 25% / 90% | 30% / 75% | 65% / 95% | 75% / 100% | 15% / 45% | 25% / 100% | 65% / 90% |
| nrm2 | other | 5% / 45% | 35% / 80% | 100% / 100% | 15% / 70% | 30% / 70% | 75% / 100% | 25% / 50% | 0% / 20% | 0% / 50% | 70% / 100% |
| dot | other | 0% / 55% | 35% / 60% | 75% / 100% | 30% / 85% | 15% / 40% | 80% / 100% | 50% / 100% | 10% / 15% | 0% / 100% | 85% / 100% |
| axpy | other | 10% / 60% | 20% / 45% | 100% / 100% | 25% / 85% | 30% / 85% | 80% / 100% | 50% / 100% | 5% / 35% | 50% / 100% | 80% / 95% |
| popcount | other | 55% / 85% | 15% / 40% | 25% / 100% | 10% / 50% | 50% / 80% | 75% / 100% | 50% / 50% | 0% / 20% | 50% / 100% | 80% / 100% |
| histogram | other | 15% / 100% | 20% / 60% | 100% / 100% | 20% / 90% | 25% / 80% | 90% / 100% | 100% / 100% | 20% / 40% | 50% / 100% | 95% / 100% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-low | 3% / 40% (n=253) | 15% / 65% (n=218) |
| Qwen3.8-27B@reasoning-none | 3% / 18% (n=260) | 20% / 46% (n=220) |
| MiMo-V2.6-Pro-RL | 67% / 100% (n=52) | 61% / 100% (n=44) |
| MiMo-V2.6-Pro-RL@reasoning-none | 8% / 61% (n=260) | 17% / 76% (n=220) |
| DeepSeek-V4-Flash | 8% / 42% (n=260) | 32% / 70% (n=220) |
| DeepSeek-V4-Flash@reasoning-medium | 48% / 95% (n=260) | 69% / 99% (n=220) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 19% / 62% (n=52) | 48% / 75% (n=44) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | 2% / 6% (n=260) | 5% / 23% (n=220) |
| GLM-5.3-Flash | 23% / 85% (n=52) | 43% / 95% (n=44) |
| GLM-5.3-Flash@reasoning-none | 60% / 97% (n=260) | 70% / 95% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 111 | Qwen3.8-27B@reasoning-low | operand size mismatch for `mov' |
| 99 | NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | no such instruction: `X` |
| 48 | NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | operand type mismatch for `vmovsd' |
| 30 | MiMo-V2.6-Pro-RL@reasoning-none | no such instruction: `X` |
| 30 | Qwen3.8-27B@reasoning-low | no such instruction: `X` |
| 28 | DeepSeek-V4-Flash | operand type mismatch for `vmovsd' |
| 26 | Qwen3.8-27B@reasoning-none | operand size mismatch for `mov' |
| 24 | DeepSeek-V4-Flash | bad register name `X` |
| 22 | NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | fatal error: sys/asm.h: No such file or directory |
| 21 | Qwen3.8-27B@reasoning-none | junk `X` after expression |
| 20 | Qwen3.8-27B@reasoning-none | incorrect register `X` used with `X` suffix |
| 17 | MiMo-V2.6-Pro-RL@reasoning-none | bad register name `X` |
| 16 | DeepSeek-V4-Flash@reasoning-medium | operand type mismatch for `vmovsd' |
| 16 | Qwen3.8-27B@reasoning-none | no such instruction: `X` |
| 15 | NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | symbol `X` is already defined |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-low | 244 | 2 | 21 |
| Qwen3.8-27B@reasoning-none | 148 | 0 | 5 |
| MiMo-V2.6-Pro-RL | 96 | 0 | 17 |
| MiMo-V2.6-Pro-RL@reasoning-none | 327 | 11 | 28 |
| DeepSeek-V4-Flash | 264 | 1 | 10 |
| DeepSeek-V4-Flash@reasoning-medium | 464 | 2 | 24 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 65 | 0 | 8 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | 65 | 0 | 8 |
| GLM-5.3-Flash | 86 | 1 | 9 |
| GLM-5.3-Flash@reasoning-none | 461 | 3 | 65 |

