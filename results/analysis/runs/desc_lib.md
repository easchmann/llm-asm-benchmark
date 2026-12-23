## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 80 | 1% [0-4] | 4% [0-8] |
| MiMo-V2.6-Pro-RL | 80 | 54% [35-68] | 100% [100-100] |
| claude-haiku-4-5-20251001@thinking-off | 80 | 18% [2-42] | 48% [22-78] |
| claude-haiku-4-5-20251001@thinking-on | 80 | 28% [8-50] | 65% [50-82] |
| claude-haiku-5-5@thinking-on | 80 | 84% [64-98] | 100% [100-100] |
| claude-opus-5-5@thinking-on | 80 | 90% [75-100] | 100% [100-100] |
| claude-opus-5@thinking-off | 80 | 56% [31-80] | 96% [92-100] |
| claude-opus-5@thinking-on | 80 | 96% [95-99] | 100% [100-100] |
| claude-sonnet-5-5@thinking-on | 80 | 99% [96-100] | 100% [100-100] |
| claude-sonnet-5@thinking-off | 80 | 40% [22-57] | 84% [75-92] |
| claude-sonnet-5@thinking-on | 80 | 89% [79-95] | 100% [100-100] |
| DeepSeek-V4-Flash | 80 | 12% [0-25] | 31% [11-50] |
| Kimi-K3 | 65 | 75% [46-89] | 97% [83-100] |
| Kimi-K3.1-Pro | 80 | 98% [95-100] | 100% [100-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 80 | 4% [0-8] | 20% [10-30] |
| GLM-5.3-Flash | 80 | 26% [21-32] | 86% [78-95] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | +0 pts [+0, +0] | 0 | 4 | 0 |
| Qwen3.8-27B@reasoning-none | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| MiMo-V2.6-Pro-RL | first try | -15 pts [-30, +0] | 0 | 2 | 2 |
| MiMo-V2.6-Pro-RL | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-haiku-4-5-20251001@thinking-off | first try | -0 pts [-15, +15] | 1 | 2 | 1 |
| claude-haiku-4-5-20251001@thinking-off | after repair | -5 pts [-35, +25] | 1 | 1 | 2 |
| claude-haiku-4-5-20251001@thinking-on | first try | +10 pts [-25, +45] | 2 | 1 | 1 |
| claude-haiku-4-5-20251001@thinking-on | after repair | -30 pts [-75, +0] | 0 | 2 | 2 |
| claude-haiku-5-5@thinking-on | first try | +15 pts [+0, +30] | 2 | 2 | 0 |
| claude-haiku-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-opus-5-5@thinking-on | first try | +20 pts [-15, +75] | 1 | 2 | 1 |
| claude-opus-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-opus-5@thinking-off | first try | +5 pts [-15, +30] | 1 | 2 | 1 |
| claude-opus-5@thinking-off | after repair | +0 pts [-15, +15] | 1 | 2 | 1 |
| claude-opus-5@thinking-on | first try | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-opus-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-sonnet-5-5@thinking-on | first try | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-sonnet-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| claude-sonnet-5@thinking-off | first try | -5 pts [-40, +20] | 2 | 1 | 1 |
| claude-sonnet-5@thinking-off | after repair | -15 pts [-60, +15] | 1 | 2 | 1 |
| claude-sonnet-5@thinking-on | first try | +5 pts [-10, +20] | 2 | 1 | 1 |
| claude-sonnet-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| DeepSeek-V4-Flash | first try | +5 pts [-15, +30] | 1 | 2 | 1 |
| DeepSeek-V4-Flash | after repair | +15 pts [-10, +40] | 2 | 1 | 1 |
| Kimi-K3 | first try | +10 pts [-10, +30] | 2 | 1 | 1 |
| Kimi-K3 | after repair | -12 pts [-38, +0] | 0 | 3 | 1 |
| Kimi-K3.1-Pro | first try | +0 pts [+0, +0] | 0 | 4 | 0 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 4 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -5 pts [-15, +0] | 0 | 3 | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | +10 pts [-15, +45] | 1 | 2 | 1 |
| GLM-5.3-Flash | first try | -10 pts [-30, +10] | 1 | 1 | 2 |
| GLM-5.3-Flash | after repair | -20 pts [-50, +10] | 1 | 1 | 2 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 0% / 0% | 5% / 10% | 0% / 5% | 0% / 0% |
| MiMo-V2.6-Pro-RL | 60% / 100% | 50% / 100% | 60% / 100% | 45% / 100% |
| claude-haiku-4-5-20251001@thinking-off | 15% / 45% | 20% / 70% | 20% / 35% | 15% / 40% |
| claude-haiku-4-5-20251001@thinking-on | 25% / 85% | 25% / 80% | 25% / 40% | 35% / 55% |
| claude-haiku-5-5@thinking-on | 70% / 100% | 85% / 100% | 95% / 100% | 85% / 100% |
| claude-opus-5-5@thinking-on | 75% / 100% | 95% / 100% | 95% / 100% | 95% / 100% |
| claude-opus-5@thinking-off | 55% / 95% | 50% / 100% | 60% / 95% | 60% / 95% |
| claude-opus-5@thinking-on | 100% / 100% | 100% / 100% | 85% / 100% | 100% / 100% |
| claude-sonnet-5-5@thinking-on | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% |
| claude-sonnet-5@thinking-off | 50% / 95% | 35% / 80% | 30% / 80% | 45% / 80% |
| claude-sonnet-5@thinking-on | 85% / 100% | 85% / 100% | 95% / 100% | 90% / 100% |
| DeepSeek-V4-Flash | 15% / 30% | 10% / 30% | 5% / 20% | 20% / 45% |
| Kimi-K3 | 75% / 100% | 75% / 94% | 69% / 100% | 82% / 94% |
| Kimi-K3.1-Pro | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 5% / 15% | 5% / 20% | 5% / 20% | 0% / 25% |
| GLM-5.3-Flash | 35% / 95% | 30% / 95% | 15% / 80% | 25% / 75% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: small sizes pass | crash SIGSEGV | wrong: ABI | wrong: all sizes | incomplete | timeout | link_fail | wrong: other | crash SIGABRT | crash SIGILL | crash SIGBUS | extract_fail | wrong: input modified |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 79 | 86% | 4% | 3% | 0% | 0% | 5% | 1% | 1% | 0% | 0% | 0% | 0% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 37 | 54% | 24% | 14% | 5% | 0% | 0% | 0% | 0% | 0% | 0% | 3% | 0% | 0% | 0% |
| claude-haiku-4-5-20251001@thinking-off | 66 | 55% | 23% | 14% | 5% | 0% | 0% | 3% | 0% | 2% | 0% | 0% | 0% | 0% | 0% |
| claude-haiku-4-5-20251001@thinking-on | 58 | 67% | 7% | 5% | 2% | 16% | 0% | 0% | 2% | 0% | 0% | 2% | 0% | 0% | 0% |
| claude-haiku-5-5@thinking-on | 13 | 85% | 0% | 0% | 15% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5-5@thinking-on | 8 | 75% | 0% | 25% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-off | 35 | 40% | 3% | 3% | 34% | 0% | 9% | 3% | 3% | 0% | 6% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-on | 3 | 33% | 33% | 0% | 33% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-sonnet-5-5@thinking-on | 1 | 0% | 0% | 100% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-sonnet-5@thinking-off | 48 | 65% | 6% | 19% | 4% | 2% | 0% | 0% | 2% | 0% | 0% | 0% | 0% | 0% | 2% |
| claude-sonnet-5@thinking-on | 9 | 67% | 0% | 22% | 11% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash | 70 | 70% | 9% | 10% | 3% | 1% | 3% | 1% | 1% | 1% | 0% | 0% | 0% | 0% | 0% |
| Kimi-K3 | 16 | 62% | 12% | 0% | 0% | 0% | 12% | 0% | 6% | 0% | 0% | 0% | 0% | 6% | 0% |
| Kimi-K3.1-Pro | 2 | 50% | 50% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 77 | 62% | 8% | 9% | 0% | 12% | 3% | 0% | 1% | 4% | 0% | 1% | 0% | 0% | 0% |
| GLM-5.3-Flash | 59 | 29% | 42% | 10% | 2% | 5% | 0% | 5% | 0% | 0% | 5% | 0% | 2% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | claude-haiku-4-5-20251001@thinking-off | claude-haiku-4-5-20251001@thinking-on | claude-haiku-5-5@thinking-on | claude-opus-5-5@thinking-on | claude-opus-5@thinking-off | claude-opus-5@thinking-on | claude-sonnet-5-5@thinking-on | claude-sonnet-5@thinking-off | claude-sonnet-5@thinking-on | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| cg | other | 0% / 0% | 25% / 100% | 0% / 15% | 0% / 45% | 90% / 100% | 90% / 100% | 15% / 90% | 95% / 100% | 95% / 100% | 15% / 70% | 90% / 100% | 0% / 0% | 0% / 60% | 95% / 100% | 0% / 5% | 20% / 80% |
| cholesky | other | 5% / 10% | 70% / 100% | 55% / 90% | 60% / 90% | 55% / 100% | 70% / 100% | 50% / 100% | 95% / 100% | 100% / 100% | 30% / 95% | 75% / 100% | 30% / 55% | 80% / 100% | 100% / 100% | 0% / 15% | 25% / 100% |
| lu | other | 0% / 0% | 65% / 100% | 5% / 40% | 20% / 60% | 100% / 100% | 100% / 100% | 80% / 95% | 95% / 100% | 100% / 100% | 65% / 90% | 95% / 100% | 20% / 45% | 70% / 100% | 95% / 100% | 5% / 25% | 25% / 90% |
| fft | other | 0% / 5% | 55% / 100% | 10% / 45% | 30% / 65% | 90% / 100% | 100% / 100% | 80% / 100% | 100% / 100% | 100% / 100% | 50% / 80% | 95% / 100% | 0% / 25% | 95% / 100% | 100% / 100% | 10% / 35% | 35% / 75% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | nan% / nan% (n=0) | 1% / 4% (n=80) |
| MiMo-V2.6-Pro-RL | nan% / nan% (n=0) | 54% / 100% (n=80) |
| claude-haiku-4-5-20251001@thinking-off | nan% / nan% (n=0) | 18% / 48% (n=80) |
| claude-haiku-4-5-20251001@thinking-on | nan% / nan% (n=0) | 28% / 65% (n=80) |
| claude-haiku-5-5@thinking-on | nan% / nan% (n=0) | 84% / 100% (n=80) |
| claude-opus-5-5@thinking-on | nan% / nan% (n=0) | 90% / 100% (n=80) |
| claude-opus-5@thinking-off | nan% / nan% (n=0) | 56% / 96% (n=80) |
| claude-opus-5@thinking-on | nan% / nan% (n=0) | 96% / 100% (n=80) |
| claude-sonnet-5-5@thinking-on | nan% / nan% (n=0) | 99% / 100% (n=80) |
| claude-sonnet-5@thinking-off | nan% / nan% (n=0) | 40% / 84% (n=80) |
| claude-sonnet-5@thinking-on | nan% / nan% (n=0) | 89% / 100% (n=80) |
| DeepSeek-V4-Flash | nan% / nan% (n=0) | 12% / 31% (n=80) |
| Kimi-K3 | nan% / nan% (n=0) | 75% / 97% (n=65) |
| Kimi-K3.1-Pro | nan% / nan% (n=0) | 98% / 100% (n=80) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | nan% / nan% (n=0) | 4% / 20% (n=80) |
| GLM-5.3-Flash | nan% / nan% (n=0) | 26% / 86% (n=80) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 14 | Qwen3.8-27B@reasoning-none | error:  ':' without preceding '?' |
| 12 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `mov' |
| 11 | NVIDIA-Nemotron-3-Ultra-550B-A55B | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 10 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 10 | claude-sonnet-5@thinking-off | error:  ':' without preceding '?' |
| 8 | claude-haiku-4-5-20251001@thinking-off | operand size mismatch for `mov' |
| 8 | NVIDIA-Nemotron-3-Ultra-550B-A55B | no such instruction: `X` |
| 7 | claude-haiku-4-5-20251001@thinking-on | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 6 | claude-haiku-4-5-20251001@thinking-off | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 6 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 6 | Qwen3.8-27B@reasoning-none | junk `X` after expression |
| 5 | claude-haiku-4-5-20251001@thinking-on | operand type mismatch for `mov' |
| 5 | claude-opus-5-5@thinking-on | error: floating constant in preprocessor expression |
| 4 | DeepSeek-V4-Flash | bad register name `X` |
| 4 | DeepSeek-V4-Flash | expecting scale factor of 1, 2, 4, or 8: got `X` |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 3 | 0 | 0 |
| MiMo-V2.6-Pro-RL | 80 | 3 | 41 |
| claude-haiku-4-5-20251001@thinking-off | 38 | 3 | 4 |
| claude-haiku-4-5-20251001@thinking-on | 52 | 1 | 9 |
| claude-haiku-5-5@thinking-on | 80 | 0 | 14 |
| claude-opus-5-5@thinking-on | 80 | 0 | 26 |
| claude-opus-5@thinking-off | 77 | 13 | 27 |
| claude-opus-5@thinking-on | 80 | 15 | 44 |
| claude-sonnet-5-5@thinking-on | 80 | 16 | 31 |
| claude-sonnet-5@thinking-off | 67 | 19 | 11 |
| claude-sonnet-5@thinking-on | 80 | 11 | 15 |
| DeepSeek-V4-Flash | 25 | 0 | 0 |
| Kimi-K3 | 63 | 3 | 15 |
| Kimi-K3.1-Pro | 80 | 2 | 22 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 16 | 0 | 3 |
| GLM-5.3-Flash | 69 | 9 | 22 |

