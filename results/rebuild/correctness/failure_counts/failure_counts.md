# Failure counts per run, model and category

Failed attempts of the final attempt of each cell, category from the labels on main (before the re-judge). First try = round 0; all attempts = every round. Cells in a row: count.

## Labels against the frozen records

| set | labels | failed attempts in the frozen records | labels without such an attempt |
|---|---|---|---|
| main | 10157 | 10149 | 8 |
| new | 2683 | 2683 | 0 |
| claude | 1616 | 1616 | 0 |

## main: first try (round 0)

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | (all models) | 1211 | 536 | 88 | 145 | 235 | 84 | 110 | 0 | 12 | 1 |
| desc_full | Qwen/Qwen3.8-27B@reasoning-none | 438 | 284 | 21 | 53 | 54 | 3 | 15 | 0 | 8 | 0 |
| desc_full | deepseek-ai/DeepSeek-V4-Flash | 384 | 140 | 58 | 54 | 84 | 21 | 25 | 0 | 2 | 0 |
| desc_full | moonshotai/Kimi-K3 | 62 | 20 | 1 | 4 | 7 | 23 | 7 | 0 | 0 | 0 |
| desc_full | zai-org/GLM-5.3-Flash | 327 | 92 | 8 | 34 | 90 | 37 | 63 | 0 | 2 | 1 |
| desc_plan | (all models) | 1243 | 656 | 62 | 86 | 249 | 62 | 110 | 0 | 18 | 0 |
| desc_plan | Qwen/Qwen3.8-27B@reasoning-none | 458 | 372 | 18 | 11 | 36 | 5 | 6 | 0 | 10 | 0 |
| desc_plan | deepseek-ai/DeepSeek-V4-Flash | 391 | 159 | 30 | 44 | 91 | 19 | 41 | 0 | 7 | 0 |
| desc_plan | moonshotai/Kimi-K3 | 49 | 14 | 0 | 6 | 17 | 5 | 6 | 0 | 1 | 0 |
| desc_plan | zai-org/GLM-5.3-Flash | 345 | 111 | 14 | 25 | 105 | 33 | 57 | 0 | 0 | 0 |
| desc_refplan | (all models) | 1009 | 600 | 52 | 59 | 170 | 39 | 65 | 0 | 22 | 2 |
| desc_refplan | Qwen/Qwen3.8-27B@reasoning-none | 453 | 369 | 13 | 16 | 36 | 0 | 6 | 0 | 13 | 0 |
| desc_refplan | deepseek-ai/DeepSeek-V4-Flash | 293 | 101 | 34 | 41 | 78 | 10 | 21 | 0 | 8 | 0 |
| desc_refplan | moonshotai/Kimi-K3 | 17 | 8 | 1 | 0 | 2 | 3 | 2 | 0 | 1 | 0 |
| desc_refplan | zai-org/GLM-5.3-Flash | 246 | 122 | 4 | 2 | 54 | 26 | 36 | 0 | 0 | 2 |

## main: all attempts

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | (all models) | 3233 | 1183 | 253 | 521 | 747 | 170 | 337 | 0 | 20 | 2 |
| desc_full | Qwen/Qwen3.8-27B@reasoning-none | 1479 | 791 | 61 | 231 | 286 | 12 | 83 | 0 | 15 | 0 |
| desc_full | deepseek-ai/DeepSeek-V4-Flash | 1092 | 254 | 178 | 217 | 270 | 51 | 120 | 0 | 2 | 0 |
| desc_full | moonshotai/Kimi-K3 | 66 | 20 | 1 | 4 | 8 | 25 | 8 | 0 | 0 | 0 |
| desc_full | zai-org/GLM-5.3-Flash | 596 | 118 | 13 | 69 | 183 | 82 | 126 | 0 | 3 | 2 |
| desc_plan | (all models) | 3784 | 1822 | 192 | 334 | 902 | 176 | 316 | 0 | 42 | 0 |
| desc_plan | Qwen/Qwen3.8-27B@reasoning-none | 2021 | 1381 | 99 | 125 | 317 | 18 | 48 | 0 | 33 | 0 |
| desc_plan | deepseek-ai/DeepSeek-V4-Flash | 1068 | 286 | 74 | 162 | 341 | 64 | 133 | 0 | 8 | 0 |
| desc_plan | moonshotai/Kimi-K3 | 54 | 16 | 0 | 6 | 20 | 5 | 6 | 0 | 1 | 0 |
| desc_plan | zai-org/GLM-5.3-Flash | 641 | 139 | 19 | 41 | 224 | 89 | 129 | 0 | 0 | 0 |
| desc_refplan | (all models) | 3132 | 1716 | 149 | 285 | 649 | 108 | 168 | 0 | 55 | 2 |
| desc_refplan | Qwen/Qwen3.8-27B@reasoning-none | 1997 | 1395 | 59 | 155 | 286 | 21 | 43 | 0 | 38 | 0 |
| desc_refplan | deepseek-ai/DeepSeek-V4-Flash | 751 | 176 | 83 | 124 | 260 | 33 | 62 | 0 | 13 | 0 |
| desc_refplan | moonshotai/Kimi-K3 | 18 | 9 | 1 | 0 | 2 | 3 | 2 | 0 | 1 | 0 |
| desc_refplan | zai-org/GLM-5.3-Flash | 366 | 136 | 6 | 6 | 101 | 51 | 61 | 0 | 3 | 2 |

## new: first try (round 0)

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | (all models) | 552 | 213 | 6 | 50 | 170 | 54 | 52 | 0 | 7 | 0 |
| desc_full | XiaomiMiMo/MiMo-V2.6-Pro-RL | 164 | 39 | 1 | 31 | 40 | 17 | 35 | 0 | 1 | 0 |
| desc_full | moonshotai/Kimi-K3.1-Pro | 8 | 2 | 0 | 0 | 1 | 1 | 3 | 0 | 1 | 0 |
| desc_full | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 380 | 172 | 5 | 19 | 129 | 36 | 14 | 0 | 5 | 0 |
| desc_plan | (all models) | 467 | 272 | 8 | 12 | 102 | 36 | 30 | 0 | 7 | 0 |
| desc_plan | XiaomiMiMo/MiMo-V2.6-Pro-RL | 106 | 44 | 1 | 5 | 29 | 13 | 13 | 0 | 1 | 0 |
| desc_plan | moonshotai/Kimi-K3.1-Pro | 8 | 5 | 0 | 0 | 2 | 0 | 1 | 0 | 0 | 0 |
| desc_plan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 353 | 223 | 7 | 7 | 71 | 23 | 16 | 0 | 6 | 0 |
| desc_refplan | (all models) | 327 | 204 | 4 | 5 | 54 | 42 | 16 | 0 | 2 | 0 |
| desc_refplan | XiaomiMiMo/MiMo-V2.6-Pro-RL | 51 | 23 | 1 | 1 | 4 | 11 | 11 | 0 | 0 | 0 |
| desc_refplan | moonshotai/Kimi-K3.1-Pro | 2 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| desc_refplan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 274 | 181 | 3 | 2 | 50 | 31 | 5 | 0 | 2 | 0 |

## new: all attempts

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | (all models) | 1073 | 329 | 15 | 87 | 423 | 127 | 78 | 0 | 14 | 0 |
| desc_full | XiaomiMiMo/MiMo-V2.6-Pro-RL | 196 | 48 | 1 | 36 | 49 | 21 | 40 | 0 | 1 | 0 |
| desc_full | moonshotai/Kimi-K3.1-Pro | 8 | 2 | 0 | 0 | 1 | 1 | 3 | 0 | 1 | 0 |
| desc_full | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 869 | 279 | 14 | 51 | 373 | 105 | 35 | 0 | 12 | 0 |
| desc_plan | (all models) | 1025 | 421 | 15 | 52 | 375 | 90 | 59 | 0 | 13 | 0 |
| desc_plan | XiaomiMiMo/MiMo-V2.6-Pro-RL | 124 | 49 | 1 | 7 | 33 | 16 | 17 | 0 | 1 | 0 |
| desc_plan | moonshotai/Kimi-K3.1-Pro | 8 | 5 | 0 | 0 | 2 | 0 | 1 | 0 | 0 | 0 |
| desc_plan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 893 | 367 | 14 | 45 | 340 | 74 | 41 | 0 | 12 | 0 |
| desc_refplan | (all models) | 585 | 267 | 7 | 9 | 172 | 102 | 26 | 0 | 2 | 0 |
| desc_refplan | XiaomiMiMo/MiMo-V2.6-Pro-RL | 54 | 24 | 1 | 1 | 4 | 13 | 11 | 0 | 0 | 0 |
| desc_refplan | moonshotai/Kimi-K3.1-Pro | 2 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 0 |
| desc_refplan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 529 | 243 | 6 | 6 | 168 | 89 | 15 | 0 | 2 | 0 |

## claude: first try (round 0)

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_claude | (all models) | 939 | 359 | 13 | 305 | 146 | 43 | 58 | 0 | 15 | 0 |
| desc_claude | claude-haiku-4-5-20251001@thinking-off | 360 | 150 | 6 | 87 | 63 | 16 | 38 | 0 | 0 | 0 |
| desc_claude | claude-haiku-4-5-20251001@thinking-on | 223 | 123 | 1 | 42 | 42 | 11 | 4 | 0 | 0 | 0 |
| desc_claude | claude-haiku-5-5@thinking-on | 18 | 5 | 0 | 8 | 2 | 1 | 2 | 0 | 0 | 0 |
| desc_claude | claude-opus-5-5@thinking-on | 8 | 0 | 0 | 3 | 0 | 0 | 3 | 0 | 2 | 0 |
| desc_claude | claude-opus-5@thinking-off | 81 | 10 | 0 | 49 | 14 | 5 | 3 | 0 | 0 | 0 |
| desc_claude | claude-opus-5@thinking-on | 7 | 2 | 0 | 2 | 0 | 1 | 1 | 0 | 1 | 0 |
| desc_claude | claude-sonnet-5-5@thinking-on | 16 | 1 | 0 | 0 | 0 | 0 | 5 | 0 | 10 | 0 |
| desc_claude | claude-sonnet-5@thinking-off | 181 | 53 | 6 | 89 | 20 | 9 | 2 | 0 | 2 | 0 |
| desc_claude | claude-sonnet-5@thinking-on | 45 | 15 | 0 | 25 | 5 | 0 | 0 | 0 | 0 | 0 |

## claude: all attempts

| run | model | n | A | B | C | D | E | F | G | X | unlabelled |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_claude | (all models) | 1616 | 456 | 21 | 570 | 331 | 74 | 144 | 1 | 19 | 0 |
| desc_claude | claude-haiku-4-5-20251001@thinking-off | 847 | 231 | 14 | 281 | 179 | 38 | 104 | 0 | 0 | 0 |
| desc_claude | claude-haiku-4-5-20251001@thinking-on | 330 | 130 | 1 | 77 | 99 | 13 | 10 | 0 | 0 | 0 |
| desc_claude | claude-haiku-5-5@thinking-on | 19 | 5 | 0 | 8 | 2 | 1 | 3 | 0 | 0 | 0 |
| desc_claude | claude-opus-5-5@thinking-on | 9 | 0 | 0 | 3 | 0 | 1 | 3 | 0 | 2 | 0 |
| desc_claude | claude-opus-5@thinking-off | 96 | 13 | 0 | 54 | 15 | 8 | 6 | 0 | 0 | 0 |
| desc_claude | claude-opus-5@thinking-on | 7 | 2 | 0 | 2 | 0 | 1 | 1 | 0 | 1 | 0 |
| desc_claude | claude-sonnet-5-5@thinking-on | 23 | 2 | 0 | 0 | 0 | 0 | 7 | 0 | 14 | 0 |
| desc_claude | claude-sonnet-5@thinking-off | 236 | 57 | 6 | 117 | 31 | 12 | 10 | 1 | 2 | 0 |
| desc_claude | claude-sonnet-5@thinking-on | 49 | 16 | 0 | 28 | 5 | 0 | 0 | 0 | 0 | 0 |
