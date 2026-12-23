## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 480 | 5% [2-8] | 16% [9-23] |
| MiMo-V2.6-Pro-RL | 480 | 78% [71-84] | 100% [99-100] |
| DeepSeek-V4-Flash | 480 | 19% [12-25] | 49% [41-57] |
| Kimi-K3 | 480 | 90% [86-94] | 100% [99-100] |
| Kimi-K3.1-Pro | 480 | 98% [96-100] | 100% [100-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 26% [19-35] | 66% [57-76] |
| GLM-5.3-Flash | 480 | 28% [22-35] | 83% [76-88] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | +3 pts [+0, +8] | 5 | 18 | 1 |
| Qwen3.8-27B@reasoning-none | after repair | -3 pts [-12, +7] | 5 | 13 | 6 |
| MiMo-V2.6-Pro-RL | first try | +1 pts [-6, +8] | 7 | 11 | 6 |
| MiMo-V2.6-Pro-RL | after repair | -2 pts [-4, +0] | 0 | 22 | 2 |
| DeepSeek-V4-Flash | first try | -8 pts [-19, +4] | 6 | 8 | 10 |
| DeepSeek-V4-Flash | after repair | -3 pts [-15, +11] | 7 | 7 | 10 |
| Kimi-K3 | first try | -1 pts [-8, +8] | 5 | 12 | 7 |
| Kimi-K3 | after repair | +1 pts [+0, +2] | 1 | 23 | 0 |
| Kimi-K3.1-Pro | first try | +1 pts [-3, +6] | 2 | 21 | 1 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | +2 pts [-10, +12] | 9 | 8 | 7 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | +0 pts [-10, +10] | 8 | 7 | 9 |
| GLM-5.3-Flash | first try | -11 pts [-23, -0] | 4 | 9 | 11 |
| GLM-5.3-Flash | after repair | +4 pts [-4, +13] | 8 | 11 | 5 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 3% / 19% | 3% / 13% | 5% / 13% | 7% / 17% |
| MiMo-V2.6-Pro-RL | 77% / 100% | 81% / 100% | 77% / 100% | 78% / 98% |
| DeepSeek-V4-Flash | 23% / 51% | 17% / 52% | 18% / 45% | 16% / 48% |
| Kimi-K3 | 92% / 99% | 92% / 100% | 85% / 100% | 91% / 100% |
| Kimi-K3.1-Pro | 98% / 100% | 98% / 100% | 99% / 100% | 98% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 26% / 70% | 31% / 62% | 22% / 62% | 28% / 70% |
| GLM-5.3-Flash | 34% / 81% | 28% / 84% | 27% / 81% | 23% / 85% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: small sizes pass | crash SIGSEGV | wrong: all sizes | crash SIGILL | wrong: out-of-bounds write | crash SIGABRT | wrong: ABI | link_fail | incomplete | timeout | wrong: other | wrong: input modified | extract_fail |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 458 | 84% | 3% | 4% | 3% | 1% | 0% | 0% | 1% | 1% | 2% | 0% | 0% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 106 | 42% | 28% | 7% | 4% | 9% | 1% | 3% | 3% | 1% | 0% | 1% | 1% | 0% | 1% |
| DeepSeek-V4-Flash | 391 | 46% | 13% | 19% | 7% | 4% | 3% | 2% | 2% | 2% | 0% | 0% | 1% | 0% | 0% |
| Kimi-K3 | 49 | 29% | 35% | 4% | 6% | 4% | 0% | 6% | 2% | 0% | 2% | 8% | 2% | 2% | 0% |
| Kimi-K3.1-Pro | 8 | 62% | 38% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 353 | 64% | 9% | 11% | 5% | 3% | 3% | 1% | 0% | 1% | 1% | 0% | 1% | 0% | 0% |
| GLM-5.3-Flash | 345 | 35% | 26% | 14% | 12% | 2% | 2% | 3% | 3% | 1% | 0% | 1% | 1% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|
| lower_bound | other | 5% / 20% | 40% / 100% | 35% / 55% | 60% / 100% | 90% / 100% | 10% / 45% | 15% / 50% |
| 3mm | PolyBench | 0% / 0% | 55% / 100% | 0% / 15% | 80% / 100% | 100% / 100% | 0% / 25% | 30% / 95% |
| gemver | PolyBench | 0% / 0% | 60% / 100% | 0% / 0% | 90% / 100% | 100% / 100% | 5% / 50% | 15% / 95% |
| prefix_sum | other | 30% / 50% | 60% / 95% | 5% / 25% | 75% / 100% | 100% / 100% | 10% / 55% | 15% / 50% |
| spmv | other | 0% / 10% | 75% / 100% | 25% / 65% | 85% / 100% | 80% / 100% | 30% / 55% | 0% / 55% |
| 2mm | PolyBench | 0% / 0% | 80% / 100% | 5% / 50% | 85% / 100% | 100% / 100% | 10% / 20% | 20% / 85% |
| trmm | PolyBench | 0% / 5% | 70% / 100% | 10% / 40% | 90% / 100% | 100% / 100% | 25% / 50% | 5% / 75% |
| syrk | PolyBench | 0% / 0% | 65% / 95% | 20% / 60% | 90% / 95% | 95% / 100% | 10% / 65% | 20% / 85% |
| gemm | PolyBench | 0% / 0% | 70% / 100% | 5% / 45% | 90% / 100% | 100% / 100% | 25% / 85% | 10% / 90% |
| sort8 | other | 0% / 10% | 65% / 100% | 20% / 50% | 80% / 100% | 95% / 100% | 15% / 35% | 40% / 85% |
| heat3d | PolyBench | 0% / 5% | 90% / 100% | 0% / 20% | 95% / 100% | 100% / 100% | 0% / 40% | 30% / 85% |
| bicg | PolyBench | 0% / 5% | 70% / 100% | 10% / 45% | 100% / 100% | 100% / 100% | 30% / 85% | 15% / 90% |
| jacobi2d | PolyBench | 0% / 5% | 80% / 100% | 10% / 40% | 85% / 100% | 100% / 100% | 15% / 75% | 40% / 95% |
| gesummv | PolyBench | 0% / 0% | 90% / 100% | 10% / 45% | 90% / 100% | 100% / 100% | 25% / 65% | 20% / 60% |
| atax | PolyBench | 0% / 10% | 95% / 100% | 5% / 45% | 100% / 100% | 100% / 100% | 15% / 70% | 40% / 75% |
| mvt | PolyBench | 0% / 20% | 90% / 100% | 15% / 30% | 100% / 100% | 100% / 100% | 15% / 95% | 35% / 90% |
| dot | other | 0% / 25% | 70% / 100% | 35% / 75% | 100% / 100% | 100% / 100% | 45% / 90% | 25% / 70% |
| popcount | other | 30% / 45% | 70% / 100% | 30% / 65% | 90% / 100% | 100% / 100% | 15% / 40% | 40% / 95% |
| trmv | other | 5% / 15% | 95% / 100% | 10% / 55% | 100% / 100% | 100% / 100% | 40% / 75% | 30% / 100% |
| jacobi1d | PolyBench | 5% / 10% | 95% / 100% | 25% / 70% | 95% / 100% | 100% / 100% | 40% / 90% | 40% / 90% |
| axpy | other | 5% / 20% | 100% / 100% | 40% / 85% | 85% / 100% | 100% / 100% | 60% / 90% | 40% / 100% |
| nrm2 | other | 10% / 25% | 100% / 100% | 45% / 75% | 100% / 100% | 100% / 100% | 55% / 85% | 35% / 80% |
| histogram | other | 5% / 55% | 90% / 100% | 30% / 55% | 100% / 100% | 100% / 100% | 75% / 100% | 45% / 95% |
| scal | other | 15% / 40% | 95% / 100% | 55% / 65% | 90% / 100% | 100% / 100% | 65% / 100% | 70% / 95% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | 0% / 5% (n=260) | 10% / 29% (n=220) |
| MiMo-V2.6-Pro-RL | 78% / 100% (n=260) | 78% / 100% (n=220) |
| DeepSeek-V4-Flash | 9% / 39% (n=260) | 30% / 61% (n=220) |
| Kimi-K3 | 92% / 100% (n=260) | 88% / 100% (n=220) |
| Kimi-K3.1-Pro | 100% / 100% (n=260) | 97% / 100% (n=220) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 17% / 63% (n=260) | 38% / 70% (n=220) |
| GLM-5.3-Flash | 25% / 85% (n=260) | 32% / 80% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 40 | NVIDIA-Nemotron-3-Ultra-550B-A55B | fatal error: sys/asm.h: No such file or directory |
| 33 | DeepSeek-V4-Flash | operand type mismatch for `vmovsd' |
| 30 | Qwen3.8-27B@reasoning-none | no such instruction: `X` |
| 25 | NVIDIA-Nemotron-3-Ultra-550B-A55B | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 23 | GLM-5.3-Flash | operand size mismatch for `mov' |
| 23 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 22 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 20 | NVIDIA-Nemotron-3-Ultra-550B-A55B | fatal error: asm/asm.h: No such file or directory |
| 19 | NVIDIA-Nemotron-3-Ultra-550B-A55B | no such instruction: `X` |
| 16 | Qwen3.8-27B@reasoning-none | operand size mismatch for `mov' |
| 15 | DeepSeek-V4-Flash | bad register name `X` |
| 15 | Qwen3.8-27B@reasoning-none | operand type mismatch for `vmovsd' |
| 15 | Qwen3.8-27B@reasoning-none | incorrect register `X` used with `X` suffix |
| 14 | MiMo-V2.6-Pro-RL | no such instruction: `X` |
| 14 | Qwen3.8-27B@reasoning-none | number of operands mismatch for `vxorpd' |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 75 | 0 | 2 |
| MiMo-V2.6-Pro-RL | 478 | 0 | 65 |
| DeepSeek-V4-Flash | 235 | 1 | 15 |
| Kimi-K3 | 479 | 0 | 37 |
| Kimi-K3.1-Pro | 480 | 0 | 38 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 317 | 2 | 19 |
| GLM-5.3-Flash | 397 | 1 | 41 |

