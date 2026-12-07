# Strict endpoint per variant

Rates are over all requested cells (unanswered cells count as failures). first = passes the visible tests in round 0, final = passes after repair, strict = also correct at both benchmark sizes, with poisoned registers and on the held-out tests.

| run | variant | kernel set | cohort | cells | answered | first % | final % | strict first % | strict after repair % | cpp rescue cells |
|---|---|---|---|---|---|---|---|---|---|---|
| desc_claude | claude-haiku-4-5-20251001@thinking-off | textbook | textbook-21 | 480 | 480 | 25.0 | 66.0 | 24.2 | 63.1 | 1 |
| desc_claude | claude-haiku-4-5-20251001@thinking-on | textbook | textbook-21 | 480 | 480 | 53.5 | 91.5 | 53.3 | 90.4 | 0 |
| desc_claude | claude-haiku-5-5@thinking-on | textbook | textbook-21 | 480 | 480 | 96.2 | 99.8 | 96.2 | 99.8 | 0 |
| desc_claude | claude-opus-5-5@thinking-on | textbook | textbook-21 | 480 | 480 | 98.3 | 100.0 | 98.3 | 100.0 | 0 |
| desc_claude | claude-opus-5@thinking-off | textbook | textbook-21 | 480 | 480 | 83.1 | 99.4 | 83.1 | 99.4 | 0 |
| desc_claude | claude-opus-5@thinking-on | textbook | textbook-21 | 480 | 480 | 98.5 | 100.0 | 98.5 | 100.0 | 0 |
| desc_claude | claude-sonnet-5-5@thinking-on | textbook | textbook-21 | 480 | 480 | 96.7 | 99.2 | 96.7 | 99.2 | 0 |
| desc_claude | claude-sonnet-5@thinking-off | textbook | textbook-21 | 480 | 480 | 62.3 | 97.1 | 61.9 | 96.7 | 0 |
| desc_claude | claude-sonnet-5@thinking-on | textbook | textbook-21 | 480 | 480 | 90.6 | 100.0 | 90.6 | 100.0 | 0 |
| desc_full | Qwen/Qwen3.8-27B@reasoning-none | textbook | textbook-21 | 480 | 480 | 8.8 | 34.0 | 8.5 | 32.3 | 2 |
| desc_full | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook | textbook-21 | 480 | 480 | 65.8 | 97.9 | 65.4 | 97.5 | 0 |
| desc_full | deepseek-ai/DeepSeek-V4-Flash | textbook | textbook-21 | 480 | 480 | 20.0 | 51.9 | 19.6 | 51.0 | 4 |
| desc_full | moonshotai/Kimi-K3 | textbook | textbook-21 | 480 | 480 | 87.1 | 99.8 | 87.1 | 99.8 | 0 |
| desc_full | moonshotai/Kimi-K3.1-Pro | textbook | textbook-21 | 480 | 480 | 98.3 | 100.0 | 98.3 | 100.0 | 0 |
| desc_full | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | textbook | textbook-21 | 480 | 480 | 20.8 | 64.0 | 20.2 | 62.9 | 0 |
| desc_full | zai-org/GLM-5.3-Flash | textbook | textbook-21 | 480 | 480 | 31.9 | 83.8 | 31.2 | 82.3 | 0 |
| desc_lib | Qwen/Qwen3.8-27B@reasoning-none | library | library-16 | 80 | 80 | 1.2 | 3.8 | 1.2 | 3.8 | 1 |
| desc_lib | XiaomiMiMo/MiMo-V2.6-Pro-RL | library | library-16 | 80 | 80 | 53.8 | 100.0 | 53.8 | 100.0 | 0 |
| desc_lib | claude-haiku-4-5-20251001@thinking-off | library | library-16 | 80 | 80 | 17.5 | 47.5 | 17.5 | 47.5 | 2 |
| desc_lib | claude-haiku-4-5-20251001@thinking-on | library | library-16 | 80 | 80 | 27.5 | 65.0 | 27.5 | 63.8 | 0 |
| desc_lib | claude-haiku-5-5@thinking-on | library | library-16 | 80 | 80 | 83.8 | 100.0 | 83.8 | 100.0 | 0 |
| desc_lib | claude-opus-5-5@thinking-on | library | library-16 | 80 | 80 | 90.0 | 100.0 | 90.0 | 100.0 | 0 |
| desc_lib | claude-opus-5@thinking-off | library | library-16 | 80 | 80 | 56.2 | 96.2 | 56.2 | 96.2 | 0 |
| desc_lib | claude-opus-5@thinking-on | library | library-16 | 80 | 80 | 96.2 | 100.0 | 96.2 | 100.0 | 0 |
| desc_lib | claude-sonnet-5-5@thinking-on | library | library-16 | 80 | 80 | 98.8 | 100.0 | 98.8 | 100.0 | 0 |
| desc_lib | claude-sonnet-5@thinking-off | library | library-16 | 80 | 80 | 40.0 | 83.8 | 40.0 | 81.2 | 0 |
| desc_lib | claude-sonnet-5@thinking-on | library | library-16 | 80 | 80 | 88.8 | 100.0 | 87.5 | 98.8 | 0 |
| desc_lib | deepseek-ai/DeepSeek-V4-Flash | library | library-16 | 80 | 80 | 12.5 | 31.2 | 12.5 | 31.2 | 5 |
| desc_lib | moonshotai/Kimi-K3 | library | library-16 | 80 | 65 | 61.2 | 78.8 | 61.2 | 78.8 | 0 |
| desc_lib | moonshotai/Kimi-K3.1-Pro | library | library-16 | 80 | 80 | 97.5 | 100.0 | 97.5 | 100.0 | 0 |
| desc_lib | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | library | library-16 | 80 | 80 | 3.8 | 20.0 | 2.5 | 18.8 | 0 |
| desc_lib | zai-org/GLM-5.3-Flash | library | library-16 | 80 | 80 | 26.2 | 86.2 | 26.2 | 86.2 | 0 |
| desc_plan | Qwen/Qwen3.8-27B@reasoning-none | textbook | open-weight-7 | 480 | 480 | 4.6 | 15.6 | 4.4 | 15.0 | 2 |
| desc_plan | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook | open-weight-7 | 480 | 480 | 77.9 | 99.6 | 77.9 | 99.6 | 0 |
| desc_plan | deepseek-ai/DeepSeek-V4-Flash | textbook | open-weight-7 | 480 | 480 | 18.5 | 49.0 | 17.5 | 47.3 | 5 |
| desc_plan | moonshotai/Kimi-K3 | textbook | open-weight-7 | 480 | 480 | 89.8 | 99.8 | 89.8 | 99.8 | 0 |
| desc_plan | moonshotai/Kimi-K3.1-Pro | textbook | open-weight-7 | 480 | 480 | 98.3 | 100.0 | 98.3 | 100.0 | 0 |
| desc_plan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | textbook | open-weight-7 | 480 | 480 | 26.5 | 66.0 | 26.2 | 65.2 | 0 |
| desc_plan | zai-org/GLM-5.3-Flash | textbook | open-weight-7 | 480 | 480 | 28.1 | 82.7 | 28.1 | 82.3 | 0 |
| desc_refplan | Qwen/Qwen3.8-27B@reasoning-none | textbook | open-weight-7 | 480 | 480 | 5.6 | 21.7 | 5.4 | 21.2 | 1 |
| desc_refplan | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook | open-weight-7 | 480 | 480 | 89.4 | 99.6 | 89.4 | 99.6 | 0 |
| desc_refplan | deepseek-ai/DeepSeek-V4-Flash | textbook | open-weight-7 | 480 | 480 | 39.0 | 70.4 | 38.3 | 69.6 | 2 |
| desc_refplan | moonshotai/Kimi-K3 | textbook | open-weight-7 | 480 | 480 | 96.5 | 100.0 | 96.5 | 100.0 | 0 |
| desc_refplan | moonshotai/Kimi-K3.1-Pro | textbook | open-weight-7 | 480 | 480 | 99.6 | 100.0 | 99.6 | 100.0 | 0 |
| desc_refplan | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | textbook | open-weight-7 | 480 | 480 | 42.9 | 84.8 | 42.7 | 84.4 | 0 |
| desc_refplan | zai-org/GLM-5.3-Flash | textbook | open-weight-7 | 480 | 480 | 48.8 | 96.7 | 48.3 | 95.6 | 0 |
| desc_spark | Qwen/Qwen3.8-27B@reasoning-none | spark | spark-16 | 180 | 180 | 0.6 | 1.7 | 0.6 | 1.7 | 0 |
| desc_spark | XiaomiMiMo/MiMo-V2.6-Pro-RL | spark | spark-16 | 180 | 180 | 56.1 | 98.3 | 56.1 | 96.7 | 0 |
| desc_spark | claude-haiku-4-5-20251001@thinking-off | spark | spark-16 | 180 | 180 | 0.6 | 11.7 | 0.0 | 11.1 | 5 |
| desc_spark | claude-haiku-4-5-20251001@thinking-on | spark | spark-16 | 180 | 180 | 9.4 | 40.6 | 8.9 | 38.9 | 1 |
| desc_spark | claude-haiku-5-5@thinking-on | spark | spark-16 | 180 | 180 | 82.2 | 98.9 | 77.8 | 93.3 | 0 |
| desc_spark | claude-opus-5-5@thinking-on | spark | spark-16 | 180 | 180 | 87.2 | 97.2 | 87.2 | 97.2 | 0 |
| desc_spark | claude-opus-5@thinking-off | spark | spark-16 | 180 | 180 | 57.2 | 88.9 | 56.7 | 87.8 | 0 |
| desc_spark | claude-opus-5@thinking-on | spark | spark-16 | 180 | 180 | 93.3 | 100.0 | 93.3 | 100.0 | 0 |
| desc_spark | claude-sonnet-5-5@thinking-on | spark | spark-16 | 180 | 180 | 92.2 | 100.0 | 92.2 | 100.0 | 0 |
| desc_spark | claude-sonnet-5@thinking-off | spark | spark-16 | 180 | 180 | 20.0 | 73.9 | 18.3 | 66.1 | 2 |
| desc_spark | claude-sonnet-5@thinking-on | spark | spark-16 | 180 | 180 | 88.9 | 98.9 | 74.4 | 80.6 | 0 |
| desc_spark | deepseek-ai/DeepSeek-V4-Flash | spark | spark-16 | 180 | 180 | 2.2 | 16.7 | 2.2 | 16.1 | 0 |
| desc_spark | moonshotai/Kimi-K3 | spark | spark-16 | 180 | 124 | 55.0 | 67.8 | 53.3 | 66.1 | 0 |
| desc_spark | moonshotai/Kimi-K3.1-Pro | spark | spark-16 | 180 | 180 | 86.7 | 96.1 | 81.7 | 86.1 | 0 |
| desc_spark | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | spark | spark-16 | 180 | 180 | 8.3 | 38.3 | 7.2 | 36.7 | 1 |
| desc_spark | zai-org/GLM-5.3-Flash | spark | spark-16 | 180 | 180 | 22.8 | 81.1 | 22.2 | 76.1 | 1 |
| desc_thinking | Qwen/Qwen3.8-27B@reasoning-low | textbook | textbook-21 | 480 | 471 | 8.3 | 50.8 | 8.3 | 49.0 | 0 |
| desc_thinking | Qwen/Qwen3.8-27B@reasoning-none | textbook |  | 480 | 480 | 10.8 | 30.8 | 10.0 | 29.8 | 2 |
| desc_thinking | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook |  | 96 | 96 | 64.6 | 100.0 | 63.5 | 97.9 | 0 |
| desc_thinking | XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none | textbook | textbook-21 | 480 | 480 | 12.1 | 68.1 | 10.8 | 65.6 | 0 |
| desc_thinking | deepseek-ai/DeepSeek-V4-Flash | textbook |  | 480 | 480 | 19.0 | 55.0 | 18.5 | 54.0 | 2 |
| desc_thinking | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium | textbook | textbook-21 | 480 | 480 | 57.3 | 96.7 | 56.5 | 95.8 | 0 |
| desc_thinking | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | textbook |  | 96 | 96 | 32.3 | 67.7 | 32.3 | 67.7 | 0 |
| desc_thinking | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | textbook | textbook-21 | 480 | 480 | 3.3 | 13.5 | 3.1 | 12.3 | 2 |
| desc_thinking | zai-org/GLM-5.3-Flash | textbook |  | 96 | 96 | 32.3 | 89.6 | 31.2 | 86.5 | 0 |
| desc_thinking | zai-org/GLM-5.3-Flash@reasoning-none | textbook | textbook-21 | 480 | 480 | 64.6 | 96.0 | 63.5 | 94.8 | 0 |
| desc_viac | Qwen/Qwen3.8-27B@reasoning-none | textbook | open-weight-7 | 480 | 480 | 98.1 | 99.4 | 98.1 | 99.4 | 0 |
| desc_viac | XiaomiMiMo/MiMo-V2.6-Pro-RL | textbook | open-weight-7 | 480 | 480 | 97.3 | 100.0 | 97.1 | 99.8 | 0 |
| desc_viac | deepseek-ai/DeepSeek-V4-Flash | textbook | open-weight-7 | 480 | 480 | 76.0 | 98.8 | 76.0 | 98.8 | 0 |
| desc_viac | moonshotai/Kimi-K3 | textbook | open-weight-7 | 480 | 480 | 98.5 | 100.0 | 98.5 | 100.0 | 0 |
| desc_viac | moonshotai/Kimi-K3.1-Pro | textbook | open-weight-7 | 480 | 480 | 100.0 | 100.0 | 100.0 | 100.0 | 0 |
| desc_viac | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | textbook | open-weight-7 | 480 | 480 | 99.0 | 100.0 | 99.0 | 100.0 | 0 |
| desc_viac | zai-org/GLM-5.3-Flash | textbook | open-weight-7 | 480 | 480 | 89.0 | 99.6 | 88.8 | 99.4 | 0 |

## Comparison with the paper's figure of strict pass rates (21 textbook variants)

| variant | first (rebuilt) | first (paper) | diff | after repair (rebuilt) | after repair (paper) | diff |
|---|---|---|---|---|---|---|
| Claude Haiku 4.5 (no thinking) | 24.1667 | 24.1667 | -0.0000 | 63.1250 | 63.125 | +0.0000 |
| Claude Haiku 4.5 | 53.3333 | 53.3333 | +0.0000 | 90.4167 | 90.4167 | -0.0000 |
| Claude Haiku 5.5 | 96.2500 | 96.25 | +0.0000 | 99.7917 | 99.7917 | -0.0000 |
| Claude Opus 5.5 | 98.3333 | 98.3333 | +0.0000 | 100.0000 | 100.0 | +0.0000 |
| Claude Opus 5 (no thinking) | 83.1250 | 83.125 | +0.0000 | 99.3750 | 99.375 | +0.0000 |
| Claude Opus 5 | 98.5417 | 98.5417 | -0.0000 | 100.0000 | 100.0 | +0.0000 |
| Claude Sonnet 5.5 | 96.6667 | 96.6667 | -0.0000 | 99.1667 | 99.1667 | -0.0000 |
| Claude Sonnet 5 (no thinking) | 61.8750 | 61.875 | +0.0000 | 96.6667 | 96.6667 | -0.0000 |
| Claude Sonnet 5 | 90.6250 | 90.625 | +0.0000 | 100.0000 | 100.0 | +0.0000 |
| Qwen3.8-27B | 8.5417 | 8.54167 | -0.0000 | 32.2917 | 32.2917 | -0.0000 |
| MiMo-V2.6-Pro-RL | 65.4167 | 65.4167 | -0.0000 | 97.5000 | 97.5 | +0.0000 |
| DeepSeek-V4-Flash | 19.5833 | 19.5833 | +0.0000 | 51.0417 | 51.0417 | -0.0000 |
| Kimi-K3 | 87.0833 | 87.0833 | +0.0000 | 99.7917 | 99.7917 | -0.0000 |
| Kimi-K3.1-Pro | 98.3333 | 98.3333 | +0.0000 | 100.0000 | 100.0 | +0.0000 |
| Nemotron-3-Ultra | 20.2083 | 20.2083 | +0.0000 | 62.9167 | 62.9167 | -0.0000 |
| GLM-5.3-Flash | 31.2500 | 31.25 | +0.0000 | 82.2917 | 82.2917 | -0.0000 |
| Qwen3.8-27B (reasoning) | 8.3333 | 8.33333 | +0.0000 | 48.9583 | 48.9583 | +0.0000 |
| MiMo-V2.6-Pro-RL (no reasoning) | 10.8333 | 10.8333 | +0.0000 | 65.6250 | 65.625 | +0.0000 |
| DeepSeek-V4-Flash (reasoning) | 56.4583 | 56.4583 | +0.0000 | 95.8333 | 95.8333 | +0.0000 |
| Nemotron-3-Ultra (no reasoning) | 3.1250 | 3.125 | +0.0000 | 12.2917 | 12.2917 | -0.0000 |
| GLM-5.3-Flash ("no reasoning") | 63.5417 | 63.5417 | -0.0000 | 94.7917 | 94.7917 | -0.0000 |

Paper variants without a match in the rebuilt data: []

## Missing checks (final passing answers without a row in the check; counted as not ok)

none
