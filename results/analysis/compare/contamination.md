## Pass rate by kernel source (first try / after repair, cells)

PolyBench = 13 kernels from PolyBench 4.2; BLAS-1 = axpy dot nrm2 scal (reference-BLAS style, written by us); self-written = prefix_sum histogram popcount spmv lower_bound sort8; trmv is shown separately (not in PolyBench 4.2). Differences in percentage points with 95% CI from a bootstrap that resamples kernels within each group.

| model | PolyBench | BLAS-1 | self-written | trmv | PB - self, first try | PB - self, after repair |
|---|---|---|---|---|---|---|
| claude-opus-5-5@thinking-on | 98% / 100% (260) | 100% / 100% (80) | 97% / 100% (120) | 100% / 100% (20) | +2 [-3, +9] | +0 [+0, +0] |
| claude-opus-5@thinking-on | 98% / 100% (260) | 99% / 100% (80) | 100% / 100% (120) | 100% / 100% (20) | -2 [-4, -1] | +0 [+0, +0] |
| Kimi-K3.1-Pro | 98% / 100% (260) | 99% / 100% (80) | 98% / 100% (120) | 100% / 100% (20) | +1 [-2, +4] | +0 [+0, +0] |
| Kimi-K3 | 86% / 100% (260) | 86% / 99% (80) | 90% / 100% (120) | 90% / 100% (20) | -4 [-10, +2] | +0 [+0, +0] |
| MiMo-V2.6-Pro-RL | 62% / 98% (260) | 70% / 92% (80) | 71% / 100% (120) | 75% / 100% (20) | -9 [-22, +3] | -2 [-3, -0] |
| Qwen3.8-27B@reasoning-none | 2% / 20% (260) | 20% / 60% (80) | 15% / 43% (120) | 10% / 55% (20) | -13 [-20, -5] | -23 [-44, -2] |
| claude-haiku-4-5-20251001@thinking-off | 15% / 61% (260) | 30% / 71% (80) | 35% / 68% (120) | 70% / 95% (20) | -20 [-45, +4] | -7 [-25, +11] |
| claude-haiku-4-5-20251001@thinking-on | 49% / 92% (260) | 65% / 92% (80) | 52% / 90% (120) | 75% / 95% (20) | -4 [-28, +20] | +2 [-9, +15] |
| claude-haiku-5-5@thinking-on | 97% / 100% (260) | 98% / 100% (80) | 93% / 100% (120) | 95% / 100% (20) | +4 [-3, +12] | -0 [-1, +0] |
| claude-opus-5@thinking-off | 78% / 99% (260) | 99% / 100% (80) | 83% / 100% (120) | 90% / 100% (20) | -6 [-20, +8] | -1 [-3, +0] |
| claude-sonnet-5-5@thinking-on | 98% / 99% (260) | 100% / 100% (80) | 92% / 98% (120) | 100% / 100% (20) | +6 [-3, +15] | +1 [-2, +5] |
| claude-sonnet-5@thinking-off | 53% / 96% (260) | 91% / 99% (80) | 63% / 99% (120) | 65% / 95% (20) | -11 [-43, +22] | -3 [-6, -1] |
| claude-sonnet-5@thinking-on | 94% / 100% (260) | 98% / 100% (80) | 82% / 100% (120) | 70% / 100% (20) | +11 [+3, +19] | +0 [+0, +0] |
| DeepSeek-V4-Flash | 8% / 41% (260) | 38% / 68% (80) | 29% / 61% (120) | 50% / 80% (20) | -21 [-29, -12] | -20 [-36, -3] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 12% / 55% (260) | 44% / 90% (80) | 27% / 66% (120) | 15% / 60% (20) | -15 [-28, -1] | -10 [-24, +5] |
| GLM-5.3-Flash | 24% / 83% (260) | 44% / 89% (80) | 41% / 82% (120) | 30% / 75% (20) | -17 [-32, -2] | +1 [-11, +16] |
| all models | 61% / 84% (4160) | 74% / 91% (1280) | 67% / 88% (1920) | 71% / 91% (320) | -6 [-13, +1] | -4 [-8, -0] |

## PolyBench vs self-written per level (first try / after repair)

If the models recalled PolyBench implementations, the PolyBench advantage should not shrink when the description moves away from the C code (L0) to prose (L3); the last columns give the L0 - L3 drop.

| model | kernels | L0 | L1 | L2 | L3 | L0 - L3 first | L0 - L3 repaired |
|---|---|---|---|---|---|---|---|
| claude-opus-5-5@thinking-on | PolyBench | 100% / 100% | 97% / 100% | 98% / 100% | 98% / 100% | +2 [+0, +5] | +0 [+0, +0] |
| claude-opus-5-5@thinking-on | self-written | 97% / 100% | 97% / 100% | 100% / 100% | 93% / 100% | +3 [+0, +10] | +0 [+0, +0] |
| claude-opus-5@thinking-on | PolyBench | 100% / 100% | 95% / 100% | 97% / 100% | 98% / 100% | +2 [+0, +5] | +0 [+0, +0] |
| claude-opus-5@thinking-on | self-written | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | +0 [+0, +0] | +0 [+0, +0] |
| Kimi-K3.1-Pro | PolyBench | 98% / 100% | 98% / 100% | 98% / 100% | 98% / 100% | +0 [-5, +5] | +0 [+0, +0] |
| Kimi-K3.1-Pro | self-written | 100% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | +0 [+0, +0] | +0 [+0, +0] |
| Kimi-K3 | PolyBench | 78% / 100% | 85% / 100% | 91% / 100% | 89% / 100% | -11 [-22, +2] | +0 [+0, +0] |
| Kimi-K3 | self-written | 90% / 100% | 93% / 100% | 93% / 100% | 83% / 100% | +7 [-7, +17] | +0 [+0, +0] |
| MiMo-V2.6-Pro-RL | PolyBench | 72% / 98% | 58% / 98% | 60% / 97% | 55% / 100% | +17 [+0, +34] | -2 [-5, +0] |
| MiMo-V2.6-Pro-RL | self-written | 60% / 100% | 80% / 100% | 70% / 100% | 73% / 100% | -13 [-40, +10] | +0 [+0, +0] |
| Qwen3.8-27B@reasoning-none | PolyBench | 6% / 28% | 0% / 20% | 2% / 14% | 2% / 18% | +5 [+0, +9] | +9 [-6, +25] |
| Qwen3.8-27B@reasoning-none | self-written | 17% / 50% | 17% / 37% | 20% / 47% | 7% / 40% | +10 [-7, +27] | +10 [-20, +30] |
| claude-haiku-4-5-20251001@thinking-off | PolyBench | 17% / 68% | 14% / 60% | 20% / 62% | 11% / 55% | +6 [-5, +18] | +12 [-5, +29] |
| claude-haiku-4-5-20251001@thinking-off | self-written | 37% / 70% | 27% / 70% | 33% / 60% | 43% / 73% | -7 [-13, +0] | -3 [-33, +23] |
| claude-haiku-4-5-20251001@thinking-on | PolyBench | 49% / 91% | 57% / 92% | 42% / 94% | 48% / 89% | +2 [-12, +17] | +2 [-8, +12] |
| claude-haiku-4-5-20251001@thinking-on | self-written | 60% / 93% | 50% / 93% | 60% / 90% | 40% / 83% | +20 [+3, +40] | +10 [-7, +33] |
| claude-haiku-5-5@thinking-on | PolyBench | 97% / 100% | 100% / 100% | 94% / 98% | 98% / 100% | -2 [-5, +0] | +0 [+0, +0] |
| claude-haiku-5-5@thinking-on | self-written | 97% / 100% | 90% / 100% | 97% / 100% | 90% / 100% | +7 [+0, +13] | +0 [+0, +0] |
| claude-opus-5@thinking-off | PolyBench | 86% / 100% | 77% / 98% | 74% / 98% | 74% / 98% | +12 [-2, +29] | +2 [+0, +5] |
| claude-opus-5@thinking-off | self-written | 93% / 100% | 77% / 100% | 77% / 100% | 87% / 100% | +7 [-7, +23] | +0 [+0, +0] |
| claude-sonnet-5-5@thinking-on | PolyBench | 98% / 100% | 97% / 100% | 98% / 98% | 97% / 98% | +2 [-3, +6] | +2 [+0, +5] |
| claude-sonnet-5-5@thinking-on | self-written | 97% / 100% | 93% / 100% | 83% / 93% | 93% / 100% | +3 [+0, +10] | +0 [+0, +0] |
| claude-sonnet-5@thinking-off | PolyBench | 52% / 95% | 55% / 97% | 55% / 95% | 48% / 95% | +5 [-15, +26] | +0 [-8, +8] |
| claude-sonnet-5@thinking-off | self-written | 60% / 100% | 63% / 100% | 67% / 97% | 63% / 100% | -3 [-10, +0] | +0 [+0, +0] |
| claude-sonnet-5@thinking-on | PolyBench | 94% / 100% | 92% / 100% | 97% / 100% | 92% / 100% | +2 [-9, +11] | +0 [+0, +0] |
| claude-sonnet-5@thinking-on | self-written | 80% / 100% | 90% / 100% | 80% / 100% | 80% / 100% | +0 [-13, +13] | +0 [+0, +0] |
| DeepSeek-V4-Flash | PolyBench | 6% / 49% | 6% / 42% | 8% / 32% | 12% / 40% | -6 [-14, +2] | +9 [-5, +23] |
| DeepSeek-V4-Flash | self-written | 40% / 63% | 23% / 60% | 23% / 60% | 30% / 60% | +10 [-20, +47] | +3 [-23, +33] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | PolyBench | 15% / 65% | 11% / 58% | 11% / 49% | 9% / 49% | +6 [-6, +18] | +15 [+0, +31] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | self-written | 43% / 77% | 17% / 60% | 17% / 67% | 30% / 60% | +13 [-3, +30] | +17 [+0, +37] |
| GLM-5.3-Flash | PolyBench | 20% / 83% | 26% / 85% | 25% / 83% | 26% / 83% | -6 [-12, +0] | +0 [-11, +11] |
| GLM-5.3-Flash | self-written | 33% / 83% | 30% / 80% | 40% / 73% | 60% / 93% | -27 [-37, -13] | -10 [-27, +7] |
| all models | PolyBench | 62% / 86% | 61% / 84% | 61% / 83% | 60% / 83% | +2 [-0, +5] | +3 [+2, +4] |
| all models | self-written | 69% / 90% | 65% / 88% | 66% / 87% | 67% / 88% | +2 [-2, +6] | +2 [-2, +6] |

## Difference PolyBench - self-written at L2+L3 only (percentage points, 95% CI)

| model | first try PB / self | difference | after repair PB / self | difference |
|---|---|---|---|---|
| claude-opus-5-5@thinking-on | 98% / 97% | +2 [-4, +10] | 100% / 100% | +0 [+0, +0] |
| claude-opus-5@thinking-on | 98% / 100% | -2 [-6, +0] | 100% / 100% | +0 [+0, +0] |
| Kimi-K3.1-Pro | 98% / 95% | +3 [-2, +10] | 100% / 100% | +0 [+0, +0] |
| Kimi-K3 | 90% / 88% | +2 [-7, +10] | 100% / 100% | +0 [+0, +0] |
| MiMo-V2.6-Pro-RL | 58% / 72% | -14 [-27, -1] | 98% / 100% | -2 [-4, +0] |
| Qwen3.8-27B@reasoning-none | 2% / 13% | -12 [-19, -4] | 16% / 43% | -27 [-52, -4] |
| claude-haiku-4-5-20251001@thinking-off | 15% / 38% | -23 [-49, +0] | 58% / 67% | -8 [-31, +15] |
| claude-haiku-4-5-20251001@thinking-on | 45% / 50% | -5 [-28, +17] | 92% / 87% | +5 [-10, +26] |
| claude-haiku-5-5@thinking-on | 96% / 93% | +3 [-4, +9] | 99% / 100% | -1 [-2, +0] |
| claude-opus-5@thinking-off | 74% / 82% | -8 [-28, +12] | 98% / 100% | -2 [-4, +0] |
| claude-sonnet-5-5@thinking-on | 98% / 88% | +9 [-4, +23] | 98% / 97% | +2 [-4, +10] |
| claude-sonnet-5@thinking-off | 52% / 65% | -13 [-46, +19] | 95% / 98% | -3 [-8, +2] |
| claude-sonnet-5@thinking-on | 95% / 80% | +15 [+6, +24] | 100% / 100% | +0 [+0, +0] |
| DeepSeek-V4-Flash | 10% / 27% | -17 [-33, +1] | 36% / 60% | -24 [-45, -1] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | 10% / 23% | -13 [-27, +0] | 49% / 63% | -14 [-31, +3] |
| GLM-5.3-Flash | 25% / 50% | -25 [-43, -9] | 83% / 83% | -0 [-13, +13] |
| all models | 60% / 66% | -6 [-14, +1] | 83% / 87% | -5 [-10, +1] |

## Spark: Flash-X port vs reimplementation (first try / after repair, cells)

flattening and faceflux exist in both versions (same mathematics, different code); the paired columns use only these two kernels.

| model | all 7 Flash-X port | both reimpl. | port (flat.+faceflux) | reimpl. (flat.+faceflux) | spark_flattening | ni_flattening | spark_faceflux | ni_faceflux |
|---|---|---|---|---|---|---|---|---|

(no replies in data/freeze/results/desc_renamed/raw)

## Renamed and restructured PolyBench variants vs the originals (same models, kernels, levels and repeats)

Originals restricted to the variants' kernels, levels and repeats (rep0-2). Difference renamed - original in percentage points, paired by kernel, 95% CI by bootstrap over the six kernels.

| model | renamed cells | first try orig -> renamed | difference | after repair orig -> renamed | difference | first round names PolyBench |
|---|---|---|---|---|---|---|
| claude-opus-5@thinking-on | 36 | 100% -> 100% | +0 [+0, +0] | 100% -> 100% | +0 [+0, +0] | 0/0 -> 0/0 |
| Kimi-K3.1-Pro | 36 | 100% -> 97% | -3 [-8, +0] | 100% -> 100% | +0 [+0, +0] | 0/0 -> 0/0 |
| Kimi-K3 | 36 | 92% -> 92% | +0 [-8, +8] | 100% -> 100% | +0 [+0, +0] | 0/0 -> 0/0 |
| MiMo-V2.6-Pro-RL | 36 | 67% -> 56% | -11 [-22, -3] | 100% -> 100% | +0 [+0, +0] | 0/0 -> 0/0 |

## Per kernel (all four models): first try / after repair, originals (rep0-2) vs renamed

| variant | original | original | renamed |
|---|---|---|---|
| rn_bicg | bicg | 88% / 100% (24) | 88% / 100% (24) |
| rn_gemm | gemm | 88% / 100% (24) | 88% / 100% (24) |
| rn_gesummv | gesummv | 88% / 100% (24) | 83% / 100% (24) |
| rn_jacobi1d | jacobi1d | 100% / 100% (24) | 92% / 100% (24) |
| rn_mvt | mvt | 88% / 100% (24) | 83% / 100% (24) |
| rn_trmm | trmm | 88% / 100% (24) | 83% / 100% (24) |

