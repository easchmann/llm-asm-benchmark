## Cells lost to '#' comments read as preprocessor directives

Cells whose final round failed with a preprocessor error. Their rounds with that error were rebuilt with the '#' comment lines turned into '//' comments (directives used on purpose kept) and checked as usual; rescued = a round that then passes (the earliest is counted). Upper bound: without the error the repair loop would have taken a different path.

| model (run) | answered cells | final failure with a preprocessor error | share | rescued | pass-rate gain (points) |
|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | 480 | 5 | 1.0% | 1 | 0.2% |
| Qwen3.8-27B@reasoning-none (desc_full) | 480 | 16 | 3.3% | 2 | 0.4% |
| DeepSeek-V4-Flash (desc_full) | 480 | 8 | 1.7% | 4 | 0.8% |
| Qwen3.8-27B@reasoning-none (desc_lib) | 80 | 18 | 22.5% | 1 | 1.2% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | 80 | 5 | 6.2% | 2 | 2.5% |
| claude-sonnet-5@thinking-off (desc_lib) | 80 | 1 | 1.2% | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_lib) | 79 | 13 | 16.5% | 5 | 6.3% |
| Qwen3.8-27B@reasoning-none (desc_plan) | 479 | 15 | 3.1% | 2 | 0.4% |
| DeepSeek-V4-Flash (desc_plan) | 479 | 12 | 2.5% | 5 | 1.0% |
| Qwen3.8-27B@reasoning-none (desc_refplan) | 480 | 19 | 4.0% | 1 | 0.2% |
| DeepSeek-V4-Flash (desc_refplan) | 479 | 5 | 1.0% | 2 | 0.4% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | 480 | 16 | 3.3% | 2 | 0.4% |
| MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | 480 | 1 | 0.2% | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_thinking) | 480 | 7 | 1.5% | 2 | 0.4% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | 480 | 4 | 0.8% | 2 | 0.4% |

## Stage of the last such round of the cells not rescued

| stage after the fix | cells |
|---|---|
| assemble_fail | 56 |
| wrong | 38 |
| crash | 17 |
| timeout | 2 |
| link_fail | 1 |

