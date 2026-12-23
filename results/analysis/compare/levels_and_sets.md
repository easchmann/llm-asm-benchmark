Source: /Users/elenaaschmann/llm-asm-review/llm-asm-artifact/freeze/results (+ desc_lib extra: -)

## Answered textbook cells per variant and level

| variant | cells | L0 | L1 | L2 | L3 | kernels |
|---|---|---|---|---|---|---|
| Claude Opus 5 | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Opus 5.5 | 480 | 120 | 120 | 120 | 120 | 24 |
| Kimi-K3.1-Pro | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Sonnet 5.5 | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Haiku 5.5 | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Sonnet 5 | 480 | 120 | 120 | 120 | 120 | 24 |
| Kimi-K3 | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Opus 5 (no thinking) | 480 | 120 | 120 | 120 | 120 | 24 |
| MiMo-V2.6-Pro-RL | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Sonnet 5 (no thinking) | 480 | 120 | 120 | 120 | 120 | 24 |
| DeepSeek-V4-Flash (reasoning) | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Haiku 4.5 | 480 | 120 | 120 | 120 | 120 | 24 |
| GLM-5.3-Flash | 480 | 120 | 120 | 120 | 120 | 24 |
| GLM-5.3-Flash (no reasoning) | 480 | 120 | 120 | 120 | 120 | 24 |
| Claude Haiku 4.5 (no thinking) | 480 | 120 | 120 | 120 | 120 | 24 |
| Nemotron-3-Ultra | 480 | 120 | 120 | 120 | 120 | 24 |
| DeepSeek-V4-Flash | 480 | 120 | 120 | 120 | 120 | 24 |
| MiMo-V2.6-Pro-RL (no reasoning) | 480 | 120 | 120 | 120 | 120 | 24 |
| Qwen3.8-27B | 480 | 120 | 120 | 120 | 120 | 24 |
| Qwen3.8-27B (reasoning) | 471 | 119 | 117 | 118 | 117 | 24 |
| Nemotron-3-Ultra (no reasoning) | 480 | 120 | 120 | 120 | 120 | 24 |

## Pass rate per level (first try / after repair)

| variant | L0 | L1 | L2 | L3 | all |
|---|---|---|---|---|---|
| Claude Opus 5 | 100 / 100 | 98 / 100 | 98 / 100 | 99 / 100 | 99 / 100 |
| Claude Opus 5.5 | 99 / 100 | 98 / 100 | 99 / 100 | 98 / 100 | 98 / 100 |
| Kimi-K3.1-Pro | 99 / 100 | 99 / 100 | 96 / 100 | 99 / 100 | 98 / 100 |
| Claude Sonnet 5.5 | 98 / 100 | 97 / 100 | 95 / 98 | 97 / 99 | 97 / 99 |
| Claude Haiku 5.5 | 97 / 100 | 98 / 100 | 94 / 99 | 97 / 100 | 96 / 100 |
| Claude Sonnet 5 | 89 / 100 | 92 / 100 | 92 / 100 | 90 / 100 | 91 / 100 |
| Kimi-K3 | 82 / 100 | 87 / 100 | 92 / 100 | 87 / 99 | 87 / 100 |
| Claude Opus 5 (no thinking) | 91 / 100 | 82 / 99 | 79 / 99 | 81 / 99 | 83 / 99 |
| MiMo-V2.6-Pro-RL | 68 / 97 | 69 / 99 | 62 / 97 | 64 / 99 | 66 / 98 |
| Claude Sonnet 5 (no thinking) | 62 / 97 | 63 / 98 | 64 / 96 | 60 / 98 | 62 / 97 |
| DeepSeek-V4-Flash (reasoning) | 60 / 98 | 53 / 97 | 55 / 97 | 61 / 96 | 57 / 97 |
| Claude Haiku 4.5 | 56 / 93 | 58 / 92 | 53 / 93 | 47 / 87 | 54 / 91 |
| GLM-5.3-Flash | 29 / 83 | 29 / 85 | 30 / 80 | 39 / 87 | 32 / 84 |
| GLM-5.3-Flash (no reasoning) | 62 / 94 | 71 / 98 | 63 / 96 | 62 / 97 | 65 / 96 |
| Claude Haiku 4.5 (no thinking) | 24 / 70 | 20 / 67 | 29 / 62 | 27 / 65 | 25 / 66 |
| Nemotron-3-Ultra | 28 / 72 | 17 / 64 | 19 / 61 | 20 / 59 | 21 / 64 |
| DeepSeek-V4-Flash | 24 / 60 | 18 / 52 | 16 / 43 | 22 / 52 | 20 / 52 |
| MiMo-V2.6-Pro-RL (no reasoning) | 13 / 72 | 11 / 66 | 14 / 73 | 10 / 61 | 12 / 68 |
| Qwen3.8-27B | 11 / 42 | 10 / 32 | 10 / 30 | 4 / 31 | 9 / 34 |
| Qwen3.8-27B (reasoning) | 8 / 55 | 8 / 44 | 8 / 55 | 10 / 53 | 8 / 52 |
| Nemotron-3-Ultra (no reasoning) | 7 / 18 | 2 / 18 | 2 / 8 | 2 / 11 | 3 / 14 |

Mean over variants (each variant weighted equally): L0 57.5 / 83.4; L1 56.1 / 81.5; L2 55.8 / 80.4; L3 56.0 / 80.6

## Reasoning effects (with - without, paired cells, 95% CI, bootstrap over kernels)

| pair | cells | first try | after repair |
|---|---|---|---|
| Claude Opus 5 vs Claude Opus 5 (no thinking) | 480 | +15 [+9, +24] | +1 [+0, +2] |
| Claude Sonnet 5 vs Claude Sonnet 5 (no thinking) | 480 | +28 [+19, +39] | +3 [+1, +5] |
| Claude Haiku 4.5 vs Claude Haiku 4.5 (no thinking) | 480 | +29 [+19, +38] | +25 [+19, +32] |
| DeepSeek-V4-Flash (reasoning) vs DeepSeek-V4-Flash | 480 | +37 [+33, +42] | +45 [+38, +52] |
| Qwen3.8-27B (reasoning) vs Qwen3.8-27B | 471 | -0 [-5, +4] | +17 [+8, +28] |
| GLM-5.3-Flash vs GLM-5.3-Flash (no reasoning) | 480 | -33 [-39, -26] | -12 [-16, -8] |
| MiMo-V2.6-Pro-RL vs MiMo-V2.6-Pro-RL (no reasoning) | 480 | +54 [+47, +60] | +30 [+23, +37] |
| Nemotron-3-Ultra vs Nemotron-3-Ultra (no reasoning) | 480 | +18 [+12, +23] | +50 [+45, +55] |

Smallest first-try reasoning effect whose 95% CI excludes zero: 15.4 pts (Claude Opus 5); half of it: 7.7 pts

## Level effect L3 - L0, first try: 95% and 90% intervals (bootstrap over kernels, 2000, seed 0), TOST

| variant | kernels | L3 - L0 | 95% CI | 90% CI | max |90% bound| | equiv. ±5 | equiv. ±7.5 | equiv. ±10 | equiv. ±15 |
|---|---|---|---|---|---|---|---|---|---|
| Claude Opus 5 | 24 | -0.8 | [-2, +0] | [-2, +0] | 2.5 | yes | yes | yes | yes |
| Claude Opus 5.5 | 24 | -1.7 | [-4, +0] | [-3, +0] | 3.3 | yes | yes | yes | yes |
| Kimi-K3.1-Pro | 24 | +0.0 | [-2, +2] | [-2, +2] | 1.7 | yes | yes | yes | yes |
| Claude Sonnet 5.5 | 24 | -1.7 | [-5, +2] | [-4, +1] | 4.2 | yes | yes | yes | yes |
| Claude Haiku 5.5 | 24 | +0.0 | [-3, +3] | [-2, +2] | 2.5 | yes | yes | yes | yes |
| Claude Sonnet 5 | 24 | +0.8 | [-6, +8] | [-4, +7] | 6.7 | no | yes | yes | yes |
| Kimi-K3 | 24 | +4.2 | [-5, +13] | [-3, +12] | 11.7 | no | no | no | yes |
| Claude Opus 5 (no thinking) | 24 | -10.0 | [-20, -2] | [-18, -3] | 18.3 | no | no | no | no |
| MiMo-V2.6-Pro-RL | 24 | -3.3 | [-17, +10] | [-14, +7] | 14.2 | no | no | no | yes |
| Claude Sonnet 5 (no thinking) | 24 | -1.7 | [-13, +10] | [-12, +8] | 11.7 | no | no | no | yes |
| DeepSeek-V4-Flash (reasoning) | 24 | +0.8 | [-12, +14] | [-10, +12] | 12.5 | no | no | no | yes |
| Claude Haiku 4.5 | 24 | -9.2 | [-20, +1] | [-18, -0] | 18.3 | no | no | no | no |
| GLM-5.3-Flash | 24 | +10.0 | [+2, +17] | [+4, +16] | 15.8 | no | no | no | no |
| GLM-5.3-Flash (no reasoning) | 24 | -0.8 | [-14, +13] | [-12, +11] | 12.5 | no | no | no | yes |
| Claude Haiku 4.5 (no thinking) | 24 | +2.5 | [-6, +11] | [-5, +9] | 9.2 | no | no | yes | yes |
| Nemotron-3-Ultra | 24 | -7.5 | [-18, +2] | [-16, +1] | 15.8 | no | no | no | no |
| DeepSeek-V4-Flash | 24 | -1.7 | [-12, +8] | [-10, +7] | 10.0 | no | no | no | yes |
| MiMo-V2.6-Pro-RL (no reasoning) | 24 | -3.3 | [-11, +5] | [-9, +3] | 9.2 | no | no | yes | yes |
| Qwen3.8-27B | 24 | -6.7 | [-12, -2] | [-12, -3] | 11.7 | no | no | no | yes |
| Qwen3.8-27B (reasoning) | 24 | +3.7 | [-3, +11] | [-2, +10] | 10.0 | no | no | yes | yes |
| Nemotron-3-Ultra (no reasoning) | 24 | -4.2 | [-11, +2] | [-9, +1] | 9.2 | no | no | yes | yes |

Variants equivalent (90% interval inside the margin): ±5: 5 of 21, ±7.5: 6 of 21, ±10: 10 of 21, ±15: 17 of 21

Mean over the 21 variants: L3 - L0 -1.4 pts, 95% [-3, +0], 90% [-3, +0]

## Level effect L3 - L0, after repair: 95% and 90% intervals (bootstrap over kernels, 2000, seed 0), TOST

| variant | kernels | L3 - L0 | 95% CI | 90% CI | max |90% bound| | equiv. ±5 | equiv. ±7.5 | equiv. ±10 | equiv. ±15 |
|---|---|---|---|---|---|---|---|---|---|
| Claude Opus 5 | 24 | +0.0 | [+0, +0] | [+0, +0] | 0.0 | yes | yes | yes | yes |
| Claude Opus 5.5 | 24 | +0.0 | [+0, +0] | [+0, +0] | 0.0 | yes | yes | yes | yes |
| Kimi-K3.1-Pro | 24 | +0.0 | [+0, +0] | [+0, +0] | 0.0 | yes | yes | yes | yes |
| Claude Sonnet 5.5 | 24 | -0.8 | [-2, +0] | [-2, +0] | 2.5 | yes | yes | yes | yes |
| Claude Haiku 5.5 | 24 | +0.0 | [+0, +0] | [+0, +0] | 0.0 | yes | yes | yes | yes |
| Claude Sonnet 5 | 24 | +0.0 | [+0, +0] | [+0, +0] | 0.0 | yes | yes | yes | yes |
| Kimi-K3 | 24 | -0.8 | [-2, +0] | [-2, +0] | 2.5 | yes | yes | yes | yes |
| Claude Opus 5 (no thinking) | 24 | -0.8 | [-2, +0] | [-2, +0] | 2.5 | yes | yes | yes | yes |
| MiMo-V2.6-Pro-RL | 24 | +2.5 | [+0, +7] | [+0, +6] | 5.8 | no | yes | yes | yes |
| Claude Sonnet 5 (no thinking) | 24 | +0.8 | [-3, +5] | [-2, +4] | 4.2 | yes | yes | yes | yes |
| DeepSeek-V4-Flash (reasoning) | 24 | -1.7 | [-7, +2] | [-6, +2] | 5.8 | no | yes | yes | yes |
| Claude Haiku 4.5 | 24 | -6.7 | [-15, +1] | [-13, +0] | 13.3 | no | no | no | yes |
| GLM-5.3-Flash | 24 | +3.3 | [-4, +11] | [-3, +10] | 10.0 | no | no | no | yes |
| GLM-5.3-Flash (no reasoning) | 24 | +2.5 | [-3, +8] | [-2, +7] | 6.7 | no | yes | yes | yes |
| Claude Haiku 4.5 (no thinking) | 24 | -5.0 | [-18, +8] | [-16, +7] | 15.8 | no | no | no | no |
| Nemotron-3-Ultra | 24 | -12.5 | [-23, -2] | [-22, -3] | 21.7 | no | no | no | no |
| DeepSeek-V4-Flash | 24 | -7.5 | [-18, +2] | [-16, +2] | 15.8 | no | no | no | no |
| MiMo-V2.6-Pro-RL (no reasoning) | 24 | -11.7 | [-23, +0] | [-22, -2] | 22.5 | no | no | no | no |
| Qwen3.8-27B | 24 | -11.7 | [-23, +0] | [-21, -2] | 20.8 | no | no | no | no |
| Qwen3.8-27B (reasoning) | 24 | -0.4 | [-14, +13] | [-12, +11] | 11.7 | no | no | no | yes |
| Nemotron-3-Ultra (no reasoning) | 24 | -6.7 | [-16, +2] | [-14, +0] | 14.2 | no | no | no | yes |

Variants equivalent (90% interval inside the margin): ±5: 9 of 21, ±7.5: 12 of 21, ±10: 12 of 21, ±15: 16 of 21

Mean over the 21 variants: L3 - L0 -2.7 pts, 95% [-4, -1], 90% [-4, -1]

## Level x variant tests (all 21 variants, cells with all four levels)

## Per-variant level effect (any of L0-L3), permutation within blocks, first try

| variant | p | Holm-adjusted p |
|---|---|---|
| Claude Opus 5 (no thinking) | 0.0381 | 0.8 |
| Kimi-K3.1-Pro | 0.118 | 1 |
| Nemotron-3-Ultra (no reasoning) | 0.121 | 1 |
| Kimi-K3 | 0.143 | 1 |
| Nemotron-3-Ultra | 0.158 | 1 |
| GLM-5.3-Flash | 0.209 | 1 |
| Claude Haiku 4.5 | 0.243 | 1 |
| Qwen3.8-27B | 0.258 | 1 |
| DeepSeek-V4-Flash | 0.275 | 1 |
| Claude Haiku 4.5 (no thinking) | 0.298 | 1 |
| Claude Opus 5 | 0.393 | 1 |
| GLM-5.3-Flash (no reasoning) | 0.425 | 1 |
| DeepSeek-V4-Flash (reasoning) | 0.55 | 1 |
| Claude Sonnet 5.5 | 0.571 | 1 |
| Claude Opus 5.5 | 0.571 | 1 |
| MiMo-V2.6-Pro-RL | 0.675 | 1 |
| Claude Haiku 5.5 | 0.686 | 1 |
| MiMo-V2.6-Pro-RL (no reasoning) | 0.735 | 1 |
| Qwen3.8-27B (reasoning) | 0.857 | 1 |
| Claude Sonnet 5 (no thinking) | 0.893 | 1 |
| Claude Sonnet 5 | 0.898 | 1 |

## Per-variant level effect (any of L0-L3), permutation within blocks, after repair

| variant | p | Holm-adjusted p |
|---|---|---|
| Nemotron-3-Ultra (no reasoning) | 0.0409 | 0.859 |
| DeepSeek-V4-Flash | 0.0457 | 0.914 |
| MiMo-V2.6-Pro-RL (no reasoning) | 0.0855 | 1 |
| Qwen3.8-27B | 0.094 | 1 |
| Nemotron-3-Ultra | 0.158 | 1 |
| Claude Haiku 4.5 | 0.172 | 1 |
| Claude Sonnet 5.5 | 0.208 | 1 |
| Qwen3.8-27B (reasoning) | 0.299 | 1 |
| MiMo-V2.6-Pro-RL | 0.429 | 1 |
| GLM-5.3-Flash | 0.512 | 1 |
| GLM-5.3-Flash (no reasoning) | 0.639 | 1 |
| Claude Haiku 4.5 (no thinking) | 0.655 | 1 |
| Claude Sonnet 5 (no thinking) | 0.79 | 1 |
| DeepSeek-V4-Flash (reasoning) | 0.98 | 1 |
| Claude Haiku 5.5 | 1 | 1 |
| Claude Opus 5 | 1 | 1 |
| Claude Opus 5 (no thinking) | 1 | 1 |
| Claude Opus 5.5 | 1 | 1 |
| Claude Sonnet 5 | 1 | 1 |
| Kimi-K3 | 1 | 1 |
| Kimi-K3.1-Pro | 1 | 1 |

## Summary of the level tests

| endpoint | test | level main effect | level x variant |
|---|---|---|---|
| first try | LR (stratum = variant x kernel fixed effects), 6973 cells in non-constant strata | chi2 = 4.1, df 3, p = 0.253 | chi2 = 75.1, df 60, p = 0.0906 |
| first try | permutation of levels within (variant, kernel, repeat), 2513 blocks, 10000 perms | p = 0.269 | p = 0.289 |
| after repair | LR (stratum = variant x kernel fixed effects), 4791 cells in non-constant strata | chi2 = 18.6, df 3, p = 0.000328 | chi2 = 54.0, df 48, p = 0.257 |
| after repair | permutation of levels within (variant, kernel, repeat), 2513 blocks, 10000 perms | p = 0.0004 | p = 0.0644 |

## Application and library-grade kernels minus textbook kernels (per variant, 95% CI, kernels of each set resampled independently)

## application kernels (desc_spark)

| variant | cells | kernels | first % | repair % | - textbook, first | - textbook, repair |
|---|---|---|---|---|---|---|
| Claude Opus 5 | 180 | 9 | 93 | 100 | -5 [-13, +1] | +0 [+0, +0] |
| Claude Opus 5.5 | 180 | 9 | 87 | 97 | -11 [-23, -2] | -3 [-7, +0] |
| Kimi-K3.1-Pro | 180 | 9 | 87 | 96 | -12 [-30, +1] | -4 [-9, +0] |
| Claude Sonnet 5.5 | 180 | 9 | 92 | 100 | -4 [-10, +0] | +1 [+0, +2] |
| Claude Haiku 5.5 | 180 | 9 | 82 | 99 | -14 [-23, -6] | -1 [-3, +0] |
| Claude Sonnet 5 | 180 | 9 | 89 | 99 | -2 [-10, +6] | -1 [-3, +0] |
| Kimi-K3 | 124 | 8 | 80 | 98 | -7 [-27, +5] | -1 [-8, +1] |
| Claude Opus 5 (no thinking) | 180 | 9 | 57 | 89 | -26 [-47, -7] | -10 [-26, +0] |
| MiMo-V2.6-Pro-RL | 180 | 9 | 56 | 98 | -10 [-27, +5] | +0 [-3, +3] |
| Claude Sonnet 5 (no thinking) | 180 | 9 | 20 | 74 | -42 [-57, -27] | -23 [-38, -11] |
| Claude Haiku 4.5 | 180 | 9 | 9 | 41 | -44 [-55, -31] | -51 [-73, -30] |
| GLM-5.3-Flash | 180 | 9 | 23 | 81 | -9 [-21, +1] | -3 [-15, +8] |
| Claude Haiku 4.5 (no thinking) | 180 | 9 | 1 | 12 | -24 [-35, -15] | -54 [-65, -43] |
| Nemotron-3-Ultra | 180 | 9 | 8 | 38 | -12 [-21, -3] | -26 [-49, -2] |
| DeepSeek-V4-Flash | 180 | 9 | 2 | 17 | -18 [-24, -11] | -35 [-48, -22] |
| Qwen3.8-27B | 180 | 9 | 1 | 2 | -8 [-13, -4] | -32 [-42, -22] |
| mean over 16 variants |  |  |  |  | -16 [-23, -9] | -15 [-22, -9] |
| all cells pooled | 2824 |  |  |  | -16 [-24, -10] | -16 [-23, -9] |

Mean over 15 variants without Kimi-K3: first -16 [-23, -10], repair -16 [-23, -10]

application: first-try pass rate by level over all variants' cells: L0 47%, L1 49%, L2 49%, L3 49%

## library-grade kernels (desc_lib)

| variant | cells | kernels | first % | repair % | - textbook, first | - textbook, repair |
|---|---|---|---|---|---|---|
| Claude Opus 5 | 80 | 4 | 96 | 100 | -2 [-4, +0] | +0 [+0, +0] |
| Claude Opus 5.5 | 80 | 4 | 90 | 100 | -8 [-22, +2] | +0 [+0, +0] |
| Kimi-K3.1-Pro | 80 | 4 | 98 | 100 | -1 [-4, +2] | +0 [+0, +0] |
| Claude Sonnet 5.5 | 80 | 4 | 99 | 100 | +2 [-1, +6] | +1 [+0, +2] |
| Claude Haiku 5.5 | 80 | 4 | 84 | 100 | -12 [-32, +1] | +0 [+0, +1] |
| Claude Sonnet 5 | 80 | 4 | 89 | 100 | -2 [-11, +6] | +0 [+0, +0] |
| Kimi-K3 | 65 | 4 | 75 | 97 | -12 [-41, +3] | -3 [-17, +1] |
| Claude Opus 5 (no thinking) | 80 | 4 | 56 | 96 | -27 [-55, -2] | -3 [-7, +1] |
| MiMo-V2.6-Pro-RL | 80 | 4 | 54 | 100 | -12 [-32, +4] | +2 [+0, +4] |
| Claude Sonnet 5 (no thinking) | 80 | 4 | 40 | 84 | -22 [-43, -1] | -13 [-23, -4] |
| Claude Haiku 4.5 | 80 | 4 | 28 | 65 | -26 [-47, -2] | -26 [-41, -9] |
| GLM-5.3-Flash | 80 | 4 | 26 | 86 | -6 [-14, +3] | +3 [-8, +14] |
| Claude Haiku 4.5 (no thinking) | 80 | 4 | 18 | 48 | -8 [-27, +18] | -19 [-44, +10] |
| Nemotron-3-Ultra | 80 | 4 | 4 | 20 | -17 [-25, -10] | -44 [-57, -31] |
| DeepSeek-V4-Flash | 80 | 4 | 12 | 31 | -8 [-22, +7] | -21 [-44, +1] |
| Qwen3.8-27B | 80 | 4 | 1 | 4 | -8 [-12, -3] | -30 [-40, -19] |
| mean over 16 variants |  |  |  |  | -10 [-19, -5] | -10 [-16, -4] |
| all cells pooled | 1265 |  |  |  | -11 [-19, -5] | -10 [-17, -4] |

Mean over 15 variants without Kimi-K3: first -10 [-18, -4], repair -10 [-16, -4]

library-grade: first-try pass rate by level over all variants' cells: L0 54%, L1 53%, L2 53%, L3 56%

