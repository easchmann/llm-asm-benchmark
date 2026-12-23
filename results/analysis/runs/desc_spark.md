## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 180 | 1% [0-2] | 2% [0-5] |
| MiMo-V2.6-Pro-RL | 180 | 56% [40-69] | 98% [96-100] |
| claude-haiku-4-5-20251001@thinking-off | 180 | 1% [0-2] | 12% [4-21] |
| claude-haiku-4-5-20251001@thinking-on | 180 | 9% [3-19] | 41% [19-61] |
| claude-haiku-5-5@thinking-on | 180 | 82% [73-90] | 99% [97-100] |
| claude-opus-5-5@thinking-on | 180 | 87% [75-96] | 97% [94-100] |
| claude-opus-5@thinking-off | 180 | 57% [38-75] | 89% [74-100] |
| claude-opus-5@thinking-on | 180 | 93% [86-99] | 100% [100-100] |
| claude-sonnet-5-5@thinking-on | 180 | 92% [87-96] | 100% [100-100] |
| claude-sonnet-5@thinking-off | 180 | 20% [10-30] | 74% [59-86] |
| claude-sonnet-5@thinking-on | 180 | 89% [82-95] | 99% [97-100] |
| DeepSeek-V4-Flash | 180 | 2% [1-4] | 17% [7-27] |
| Kimi-K3 | 124 | 80% [61-91] | 98% [93-100] |
| Kimi-K3.1-Pro | 180 | 87% [69-99] | 96% [91-100] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 180 | 8% [2-16] | 38% [17-59] |
| GLM-5.3-Flash | 180 | 23% [13-31] | 81% [71-90] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | first try | +0 pts [+0, +0] | 0 | 9 | 0 |
| Qwen3.8-27B@reasoning-none | after repair | +2 pts [+0, +7] | 1 | 8 | 0 |
| MiMo-V2.6-Pro-RL | first try | +9 pts [-13, +31] | 4 | 2 | 3 |
| MiMo-V2.6-Pro-RL | after repair | +0 pts [-7, +7] | 1 | 7 | 1 |
| claude-haiku-4-5-20251001@thinking-off | first try | +2 pts [+0, +7] | 1 | 8 | 0 |
| claude-haiku-4-5-20251001@thinking-off | after repair | +13 pts [+2, +27] | 4 | 5 | 0 |
| claude-haiku-4-5-20251001@thinking-on | first try | +4 pts [+0, +13] | 1 | 8 | 0 |
| claude-haiku-4-5-20251001@thinking-on | after repair | +0 pts [-13, +13] | 2 | 5 | 2 |
| claude-haiku-5-5@thinking-on | first try | +7 pts [-2, +16] | 4 | 4 | 1 |
| claude-haiku-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 9 | 0 |
| claude-opus-5-5@thinking-on | first try | +11 pts [-7, +31] | 3 | 4 | 2 |
| claude-opus-5-5@thinking-on | after repair | -4 pts [-13, +0] | 0 | 8 | 1 |
| claude-opus-5@thinking-off | first try | -9 pts [-24, +9] | 2 | 2 | 5 |
| claude-opus-5@thinking-off | after repair | +0 pts [-7, +7] | 1 | 7 | 1 |
| claude-opus-5@thinking-on | first try | -7 pts [-13, +0] | 0 | 6 | 3 |
| claude-opus-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 9 | 0 |
| claude-sonnet-5-5@thinking-on | first try | -4 pts [-18, +9] | 3 | 2 | 4 |
| claude-sonnet-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 9 | 0 |
| claude-sonnet-5@thinking-off | first try | +11 pts [-2, +31] | 3 | 5 | 1 |
| claude-sonnet-5@thinking-off | after repair | +2 pts [-18, +20] | 4 | 2 | 3 |
| claude-sonnet-5@thinking-on | first try | -18 pts [-31, -4] | 0 | 4 | 5 |
| claude-sonnet-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 9 | 0 |
| DeepSeek-V4-Flash | first try | +2 pts [+0, +7] | 1 | 8 | 0 |
| DeepSeek-V4-Flash | after repair | +4 pts [-7, +16] | 3 | 4 | 2 |
| Kimi-K3 | first try | +14 pts [+5, +24] | 4 | 3 | 0 |
| Kimi-K3 | after repair | +0 pts [+0, +0] | 0 | 7 | 0 |
| Kimi-K3.1-Pro | first try | +0 pts [-7, +7] | 1 | 7 | 1 |
| Kimi-K3.1-Pro | after repair | +0 pts [+0, +0] | 0 | 9 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | first try | -2 pts [-7, +0] | 0 | 8 | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | after repair | +2 pts [-4, +9] | 2 | 6 | 1 |
| GLM-5.3-Flash | first try | +2 pts [-20, +22] | 3 | 3 | 3 |
| GLM-5.3-Flash | after repair | -16 pts [-36, +2] | 2 | 3 | 4 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 0% / 0% | 2% / 4% | 0% / 0% | 0% / 2% |
| MiMo-V2.6-Pro-RL | 56% / 98% | 49% / 98% | 56% / 100% | 64% / 98% |
| claude-haiku-4-5-20251001@thinking-off | 0% / 2% | 0% / 7% | 0% / 22% | 2% / 16% |
| claude-haiku-4-5-20251001@thinking-on | 7% / 36% | 9% / 44% | 11% / 47% | 11% / 36% |
| claude-haiku-5-5@thinking-on | 78% / 100% | 89% / 100% | 78% / 96% | 84% / 100% |
| claude-opus-5-5@thinking-on | 82% / 100% | 82% / 98% | 91% / 96% | 93% / 96% |
| claude-opus-5@thinking-off | 58% / 91% | 53% / 87% | 69% / 87% | 49% / 91% |
| claude-opus-5@thinking-on | 96% / 100% | 96% / 100% | 93% / 100% | 89% / 100% |
| claude-sonnet-5-5@thinking-on | 91% / 100% | 98% / 100% | 93% / 100% | 87% / 100% |
| claude-sonnet-5@thinking-off | 13% / 76% | 24% / 78% | 18% / 64% | 24% / 78% |
| claude-sonnet-5@thinking-on | 96% / 100% | 93% / 100% | 89% / 96% | 78% / 100% |
| DeepSeek-V4-Flash | 0% / 11% | 4% / 18% | 2% / 22% | 2% / 16% |
| Kimi-K3 | 69% / 97% | 83% / 100% | 86% / 97% | 82% / 100% |
| Kimi-K3.1-Pro | 91% / 100% | 84% / 100% | 80% / 84% | 91% / 100% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 11% / 36% | 7% / 33% | 7% / 47% | 9% / 38% |
| GLM-5.3-Flash | 18% / 84% | 27% / 89% | 27% / 82% | 20% / 69% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | crash SIGSEGV | wrong: other | wrong: ABI | wrong: all sizes | incomplete | wrong: small sizes pass | extract_fail | link_fail | wrong: out-of-bounds write | crash SIGABRT | wrong: input modified |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 179 | 93% | 2% | 0% | 1% | 1% | 2% | 0% | 1% | 1% | 1% | 0% | 0% |
| MiMo-V2.6-Pro-RL | 79 | 51% | 1% | 15% | 4% | 9% | 1% | 15% | 0% | 1% | 1% | 1% | 0% |
| claude-haiku-4-5-20251001@thinking-off | 179 | 78% | 11% | 2% | 4% | 3% | 0% | 2% | 0% | 1% | 0% | 0% | 0% |
| claude-haiku-4-5-20251001@thinking-on | 163 | 71% | 9% | 4% | 6% | 9% | 0% | 1% | 0% | 0% | 0% | 1% | 0% |
| claude-haiku-5-5@thinking-on | 32 | 81% | 0% | 6% | 3% | 0% | 0% | 6% | 0% | 3% | 0% | 0% | 0% |
| claude-opus-5-5@thinking-on | 23 | 70% | 0% | 0% | 0% | 0% | 0% | 4% | 26% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-off | 77 | 39% | 25% | 3% | 19% | 6% | 5% | 3% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-on | 12 | 25% | 0% | 8% | 25% | 0% | 0% | 8% | 33% | 0% | 0% | 0% | 0% |
| claude-sonnet-5-5@thinking-on | 14 | 36% | 29% | 0% | 0% | 14% | 0% | 14% | 0% | 0% | 0% | 7% | 0% |
| claude-sonnet-5@thinking-off | 144 | 71% | 8% | 2% | 12% | 2% | 3% | 1% | 0% | 0% | 0% | 0% | 0% |
| claude-sonnet-5@thinking-on | 20 | 40% | 5% | 5% | 5% | 10% | 0% | 10% | 25% | 0% | 0% | 0% | 0% |
| DeepSeek-V4-Flash | 176 | 81% | 5% | 2% | 2% | 2% | 5% | 2% | 0% | 3% | 0% | 0% | 0% |
| Kimi-K3 | 25 | 40% | 0% | 12% | 0% | 4% | 36% | 4% | 4% | 0% | 0% | 0% | 0% |
| Kimi-K3.1-Pro | 24 | 12% | 4% | 12% | 0% | 4% | 67% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 165 | 76% | 7% | 4% | 1% | 4% | 4% | 2% | 0% | 2% | 0% | 0% | 1% |
| GLM-5.3-Flash | 139 | 50% | 11% | 17% | 1% | 12% | 0% | 8% | 0% | 1% | 1% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | Qwen3.8-27B@reasoning-none | MiMo-V2.6-Pro-RL | claude-haiku-4-5-20251001@thinking-off | claude-haiku-4-5-20251001@thinking-on | claude-haiku-5-5@thinking-on | claude-opus-5-5@thinking-on | claude-opus-5@thinking-off | claude-opus-5@thinking-on | claude-sonnet-5-5@thinking-on | claude-sonnet-5@thinking-off | claude-sonnet-5@thinking-on | DeepSeek-V4-Flash | Kimi-K3 | Kimi-K3.1-Pro | NVIDIA-Nemotron-3-Ultra-550B-A55B | GLM-5.3-Flash |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| spark_faceflux | other | 0% / 0% | 5% / 100% | 0% / 0% | 0% / 0% | 85% / 95% | 80% / 85% | 5% / 60% | 75% / 100% | 90% / 100% | 0% / 30% | 65% / 95% | 0% / 0% | nan% / nan% | 25% / 80% | 0% / 0% | 0% / 45% |
| ni_faceflux | other | 0% / 0% | 30% / 100% | 0% / 0% | 0% / 0% | 55% / 95% | 90% / 95% | 15% / 45% | 75% / 100% | 90% / 100% | 0% / 45% | 90% / 95% | 0% / 0% | 0% / 0% | 65% / 85% | 0% / 0% | 5% / 70% |
| spark_riemann | other | 0% / 0% | 60% / 95% | 0% / 0% | 0% / 5% | 90% / 100% | 100% / 100% | 45% / 95% | 95% / 100% | 75% / 100% | 5% / 75% | 100% / 100% | 0% / 0% | 29% / 100% | 100% / 100% | 0% / 0% | 40% / 95% |
| spark_weno | other | 0% / 0% | 55% / 100% | 0% / 0% | 0% / 30% | 90% / 100% | 90% / 100% | 80% / 100% | 95% / 100% | 95% / 100% | 25% / 90% | 95% / 100% | 0% / 0% | 62% / 100% | 90% / 100% | 0% / 15% | 10% / 75% |
| ni_flattening | other | 0% / 0% | 65% / 100% | 5% / 25% | 15% / 70% | 70% / 100% | 45% / 100% | 80% / 100% | 100% / 100% | 95% / 100% | 40% / 85% | 85% / 100% | 5% / 30% | 75% / 100% | 100% / 100% | 15% / 70% | 30% / 95% |
| spark_flattening | other | 0% / 0% | 75% / 100% | 0% / 10% | 5% / 60% | 75% / 100% | 85% / 100% | 75% / 100% | 100% / 100% | 95% / 100% | 30% / 75% | 90% / 100% | 0% / 35% | 90% / 100% | 100% / 100% | 0% / 50% | 20% / 85% |
| spark_rkupdate | other | 0% / 0% | 75% / 100% | 0% / 15% | 15% / 70% | 95% / 100% | 100% / 100% | 75% / 100% | 100% / 100% | 95% / 100% | 10% / 85% | 100% / 100% | 0% / 20% | 95% / 100% | 100% / 100% | 10% / 50% | 30% / 90% |
| spark_shockdetect | other | 0% / 0% | 65% / 100% | 0% / 15% | 10% / 40% | 100% / 100% | 95% / 95% | 85% / 100% | 100% / 100% | 95% / 100% | 30% / 90% | 85% / 100% | 5% / 35% | 95% / 100% | 100% / 100% | 30% / 70% | 35% / 80% |
| spark_cfldt | other | 5% / 15% | 75% / 90% | 0% / 40% | 40% / 90% | 80% / 100% | 100% / 100% | 55% / 100% | 100% / 100% | 100% / 100% | 40% / 90% | 90% / 100% | 10% / 30% | 95% / 100% | 100% / 100% | 20% / 90% | 35% / 95% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| Qwen3.8-27B@reasoning-none | nan% / nan% (n=0) | 1% / 2% (n=180) |
| MiMo-V2.6-Pro-RL | nan% / nan% (n=0) | 56% / 98% (n=180) |
| claude-haiku-4-5-20251001@thinking-off | nan% / nan% (n=0) | 1% / 12% (n=180) |
| claude-haiku-4-5-20251001@thinking-on | nan% / nan% (n=0) | 9% / 41% (n=180) |
| claude-haiku-5-5@thinking-on | nan% / nan% (n=0) | 82% / 99% (n=180) |
| claude-opus-5-5@thinking-on | nan% / nan% (n=0) | 87% / 97% (n=180) |
| claude-opus-5@thinking-off | nan% / nan% (n=0) | 57% / 89% (n=180) |
| claude-opus-5@thinking-on | nan% / nan% (n=0) | 93% / 100% (n=180) |
| claude-sonnet-5-5@thinking-on | nan% / nan% (n=0) | 92% / 100% (n=180) |
| claude-sonnet-5@thinking-off | nan% / nan% (n=0) | 20% / 74% (n=180) |
| claude-sonnet-5@thinking-on | nan% / nan% (n=0) | 89% / 99% (n=180) |
| DeepSeek-V4-Flash | nan% / nan% (n=0) | 2% / 17% (n=180) |
| Kimi-K3 | nan% / nan% (n=0) | 80% / 98% (n=124) |
| Kimi-K3.1-Pro | nan% / nan% (n=0) | 87% / 96% (n=180) |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | nan% / nan% (n=0) | 8% / 38% (n=180) |
| GLM-5.3-Flash | nan% / nan% (n=0) | 23% / 81% (n=180) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 38 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `mov' |
| 29 | claude-haiku-4-5-20251001@thinking-off | junk `X` after expression |
| 26 | claude-sonnet-5@thinking-off | bad register name `X` |
| 23 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand type mismatch for `vmovsd' |
| 22 | claude-haiku-4-5-20251001@thinking-off | operand size mismatch for `mov' |
| 20 | Qwen3.8-27B@reasoning-none | junk `X` after expression |
| 17 | Qwen3.8-27B@reasoning-none | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 16 | claude-haiku-4-5-20251001@thinking-off | no such instruction: `X` |
| 15 | NVIDIA-Nemotron-3-Ultra-550B-A55B | junk at end of line, first unrecognized character is `X` |
| 13 | claude-sonnet-5@thinking-off | junk `X` after expression |
| 12 | DeepSeek-V4-Flash | operand type mismatch for `vmovsd' |
| 12 | DeepSeek-V4-Flash | junk `X` after expression |
| 12 | NVIDIA-Nemotron-3-Ultra-550B-A55B | operand size mismatch for `mov' |
| 12 | Qwen3.8-27B@reasoning-none | error: token "[" is not valid in preprocessor expressions |
| 11 | DeepSeek-V4-Flash | expecting scale factor of 1, 2, 4, or 8: got `X` |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | 3 | 0 | 3 |
| MiMo-V2.6-Pro-RL | 177 | 1 | 94 |
| claude-haiku-4-5-20251001@thinking-off | 21 | 1 | 13 |
| claude-haiku-4-5-20251001@thinking-on | 73 | 3 | 40 |
| claude-haiku-5-5@thinking-on | 178 | 1 | 93 |
| claude-opus-5-5@thinking-on | 175 | 1 | 96 |
| claude-opus-5@thinking-off | 160 | 8 | 78 |
| claude-opus-5@thinking-on | 180 | 12 | 111 |
| claude-sonnet-5-5@thinking-on | 180 | 22 | 100 |
| claude-sonnet-5@thinking-off | 133 | 10 | 63 |
| claude-sonnet-5@thinking-on | 178 | 2 | 100 |
| DeepSeek-V4-Flash | 30 | 1 | 11 |
| Kimi-K3 | 122 | 0 | 54 |
| Kimi-K3.1-Pro | 173 | 0 | 94 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 69 | 2 | 29 |
| GLM-5.3-Flash | 146 | 4 | 79 |

