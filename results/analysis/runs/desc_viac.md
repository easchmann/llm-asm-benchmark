## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 480 | 98% [96-100] | 99% [98-100] |
| MiMo-V2.6-Pro-RL | 480 | 97% [96-99] | 100% [100-100] |
| DeepSeek-V4-Flash | 480 | 76% [66-85] | 99% [97-100] |
| Kimi-K3 | 480 | 99% [97-100] | 100% [100-100] |
| Kimi-K3.1-Pro | 480 | 100% [100-100] | 100% [100-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 99% [98-100] | 100% [100-100] |
| GLM-5.3-Flash | 480 | 89% [83-94] | 100% [99-100] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | -3 pts [-8, +2] | 1 | 21 | 2 |
| Qwen3.8-27B@reasoning-none | after repair | -2 pts [-5, +0] | 0 | 23 | 1 |
| MiMo-V2.6-Pro-RL | first try | +1 pts [-3, +5] | 4 | 17 | 3 |
| MiMo-V2.6-Pro-RL | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| DeepSeek-V4-Flash | first try | -11 pts [-27, +5] | 3 | 12 | 9 |
| DeepSeek-V4-Flash | after repair | -2 pts [-4, +0] | 0 | 22 | 2 |
| Kimi-K3 | first try | -1 pts [-4, +2] | 1 | 21 | 2 |
| Kimi-K3 | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| Kimi-K3.1-Pro | first try | +0 pts [+0, +0] | 0 | 24 | 0 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -1 pts [-2, +0] | 0 | 23 | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| GLM-5.3-Flash | first try | -0 pts [-6, +6] | 5 | 15 | 4 |
| GLM-5.3-Flash | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 99% / 100% | 98% / 100% | 98% / 99% | 97% / 98% |
| MiMo-V2.6-Pro-RL | 97% / 100% | 97% / 100% | 98% / 100% | 98% / 100% |
| DeepSeek-V4-Flash | 82% / 100% | 79% / 98% | 72% / 98% | 71% / 98% |
| Kimi-K3 | 98% / 100% | 99% / 100% | 99% / 100% | 98% / 100% |
| Kimi-K3.1-Pro | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 99% / 100% | 100% / 100% | 98% / 100% | 98% / 100% |
| GLM-5.3-Flash | 91% / 100% | 88% / 100% | 86% / 98% | 91% / 100% |

## Why first tries fail (share of failing first tries)

| model | failing | compile_fail | wrong: all sizes | wrong: small sizes pass | crash SIGABRT | extract_fail |
|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 9 | 22% | 44% | 33% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 13 | 69% | 23% | 0% | 0% | 8% |
| DeepSeek-V4-Flash | 115 | 93% | 3% | 3% | 0% | 0% |
| Kimi-K3 | 7 | 57% | 0% | 43% | 0% | 0% |
| Kimi-K3.1-Pro | 0 | - | - | - | - | - |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 5 | 0% | 60% | 0% | 40% | 0% |
| GLM-5.3-Flash | 53 | 77% | 11% | 11% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|
| trmm | PolyBench | 75% / 100% | 90% / 100% | 50% / 85% | 95% / 100% | 100% / 100% | 100% / 100% | 60% / 95% |
| gemm | PolyBench | 100% / 100% | 95% / 100% | 40% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 55% / 100% |
| gemver | PolyBench | 100% / 100% | 100% / 100% | 35% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 70% / 100% |
| jacobi2d | PolyBench | 100% / 100% | 100% / 100% | 20% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% |
| sort8 | other | 95% / 95% | 95% / 100% | 40% / 90% | 100% / 100% | 100% / 100% | 95% / 100% | 95% / 100% |
| 2mm | PolyBench | 100% / 100% | 90% / 100% | 70% / 95% | 100% / 100% | 100% / 100% | 90% / 100% | 80% / 100% |
| heat3d | PolyBench | 100% / 100% | 90% / 100% | 85% / 100% | 100% / 100% | 100% / 100% | 90% / 100% | 65% / 95% |
| bicg | PolyBench | 100% / 100% | 100% / 100% | 55% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |
| syrk | PolyBench | 100% / 100% | 95% / 100% | 80% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 75% / 100% |
| jacobi1d | PolyBench | 90% / 90% | 100% / 100% | 70% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| atax | PolyBench | 95% / 100% | 95% / 100% | 75% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% |
| 3mm | PolyBench | 100% / 100% | 95% / 100% | 65% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| mvt | PolyBench | 100% / 100% | 100% / 100% | 85% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |
| lower_bound | other | 100% / 100% | 100% / 100% | 80% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| gesummv | PolyBench | 100% / 100% | 100% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |
| trmv | other | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 85% / 100% |
| popcount | other | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% |
| prefix_sum | other | 100% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| histogram | other | 100% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| axpy | other | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% |
| nrm2 | other | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| spmv | other | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| scal | other | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |
| dot | other | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | 97% / 99% (n=260) | 100% / 100% (n=220) |
| MiMo-V2.6-Pro-RL | 96% / 100% (n=260) | 99% / 100% (n=220) |
| DeepSeek-V4-Flash | 64% / 98% (n=260) | 90% / 99% (n=220) |
| Kimi-K3 | 98% / 100% (n=260) | 100% / 100% (n=220) |
| Kimi-K3.1-Pro | 100% / 100% (n=260) | 100% / 100% (n=220) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 98% / 100% (n=260) | 100% / 100% (n=220) |
| GLM-5.3-Flash | 82% / 99% (n=260) | 97% / 100% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 0 | 0 | 0 |
| MiMo-V2.6-Pro-RL | 0 | 0 | 0 |
| DeepSeek-V4-Flash | 0 | 0 | 0 |
| Kimi-K3 | 0 | 0 | 0 |
| Kimi-K3.1-Pro | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 0 | 0 | 0 |
| GLM-5.3-Flash | 0 | 0 | 0 |

