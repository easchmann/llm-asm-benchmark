## Passing answers rechecked with poisoned caller-saved registers

control: the drivers rebuilt with the unchanged headers; poisoned: ymm8-15, bits 64-255 of ymm0-7, rax, r10 and r11 filled with a NaN pattern before the call.

| model (run) | passing answers | pass again (control) | fail when poisoned | share |
|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | 317 | 317 | 5 | 1.6% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | 439 | 439 | 1 | 0.2% |
| claude-haiku-5-5@thinking-on (desc_claude) | 479 | 479 | 0 | 0.0% |
| claude-opus-5-5@thinking-on (desc_claude) | 480 | 480 | 0 | 0.0% |
| claude-opus-5@thinking-off (desc_claude) | 477 | 477 | 0 | 0.0% |
| claude-opus-5@thinking-on (desc_claude) | 480 | 480 | 0 | 0.0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | 476 | 476 | 0 | 0.0% |
| claude-sonnet-5@thinking-off (desc_claude) | 466 | 466 | 1 | 0.2% |
| claude-sonnet-5@thinking-on (desc_claude) | 480 | 480 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_full) | 163 | 163 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_full) | 470 | 470 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_full) | 249 | 249 | 4 | 1.6% |
| Kimi-K3 (desc_full) | 479 | 479 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_full) | 480 | 480 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | 307 | 307 | 0 | 0.0% |
| GLM-5.3-Flash (desc_full) | 402 | 402 | 1 | 0.2% |
| Qwen3.8-27B@reasoning-none (desc_lib) | 3 | 3 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_lib) | 80 | 80 | 0 | 0.0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | 38 | 38 | 0 | 0.0% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | 52 | 52 | 0 | 0.0% |
| claude-haiku-5-5@thinking-on (desc_lib) | 80 | 80 | 0 | 0.0% |
| claude-opus-5-5@thinking-on (desc_lib) | 80 | 80 | 0 | 0.0% |
| claude-opus-5@thinking-off (desc_lib) | 77 | 77 | 0 | 0.0% |
| claude-opus-5@thinking-on (desc_lib) | 80 | 80 | 0 | 0.0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | 80 | 80 | 0 | 0.0% |
| claude-sonnet-5@thinking-off (desc_lib) | 67 | 67 | 0 | 0.0% |
| claude-sonnet-5@thinking-on (desc_lib) | 80 | 80 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_lib) | 25 | 25 | 0 | 0.0% |
| Kimi-K3 (desc_lib) | 63 | 63 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_lib) | 80 | 80 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | 16 | 16 | 0 | 0.0% |
| GLM-5.3-Flash (desc_lib) | 69 | 69 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_plan) | 75 | 75 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_plan) | 478 | 478 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_plan) | 235 | 235 | 5 | 2.1% |
| Kimi-K3 (desc_plan) | 479 | 479 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_plan) | 480 | 480 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_plan) | 317 | 317 | 1 | 0.3% |
| GLM-5.3-Flash (desc_plan) | 397 | 397 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_refplan) | 104 | 104 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_refplan) | 478 | 478 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_refplan) | 338 | 338 | 0 | 0.0% |
| Kimi-K3 (desc_refplan) | 480 | 480 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_refplan) | 480 | 480 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_refplan) | 407 | 407 | 0 | 0.0% |
| GLM-5.3-Flash (desc_refplan) | 464 | 464 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | 3 | 3 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_spark) | 177 | 177 | 0 | 0.0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | 21 | 21 | 0 | 0.0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | 73 | 73 | 0 | 0.0% |
| claude-haiku-5-5@thinking-on (desc_spark) | 178 | 178 | 0 | 0.0% |
| claude-opus-5-5@thinking-on (desc_spark) | 175 | 175 | 0 | 0.0% |
| claude-opus-5@thinking-off (desc_spark) | 160 | 160 | 0 | 0.0% |
| claude-opus-5@thinking-on (desc_spark) | 180 | 180 | 0 | 0.0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | 180 | 180 | 0 | 0.0% |
| claude-sonnet-5@thinking-off (desc_spark) | 133 | 133 | 0 | 0.0% |
| claude-sonnet-5@thinking-on (desc_spark) | 178 | 178 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_spark) | 30 | 30 | 0 | 0.0% |
| Kimi-K3 (desc_spark) | 122 | 122 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_spark) | 173 | 173 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | 69 | 69 | 0 | 0.0% |
| GLM-5.3-Flash (desc_spark) | 146 | 146 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | 244 | 244 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | 148 | 148 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_thinking) | 96 | 96 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | 327 | 327 | 3 | 0.9% |
| DeepSeek-V4-Flash (desc_thinking) | 264 | 264 | 4 | 1.5% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 464 | 464 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | 65 | 65 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | 65 | 65 | 1 | 1.5% |
| GLM-5.3-Flash (desc_thinking) | 86 | 86 | 0 | 0.0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | 461 | 461 | 0 | 0.0% |
| Qwen3.8-27B@reasoning-none (desc_viac) | 477 | 477 | 0 | 0.0% |
| MiMo-V2.6-Pro-RL (desc_viac) | 480 | 480 | 0 | 0.0% |
| DeepSeek-V4-Flash (desc_viac) | 474 | 474 | 0 | 0.0% |
| Kimi-K3 (desc_viac) | 480 | 480 | 0 | 0.0% |
| Kimi-K3.1-Pro (desc_viac) | 480 | 480 | 0 | 0.0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_viac) | 480 | 480 | 0 | 0.0% |
| GLM-5.3-Flash (desc_viac) | 478 | 478 | 0 | 0.0% |

## Answers that fail when poisoned

| run | cell | stage | first failure |
|---|---|---|---|
| desc_claude | dot__L0__claude-haiku-4-5-20251001@thinking-off__rep1 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | dot__L0__claude-haiku-4-5-20251001@thinking-off__rep4 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | dot__L2__claude-haiku-4-5-20251001@thinking-off__rep3 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | dot__L3__claude-haiku-4-5-20251001@thinking-off__rep4 | crash | The program crashed with SIGSEGV (sizes passed before the crash: none). |
| desc_claude | nrm2__L3__claude-haiku-4-5-20251001@thinking-off__rep0 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | nrm2__L1__claude-haiku-4-5-20251001@thinking-on__rep2 | wrong | size 1: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | dot__L0__claude-sonnet-5@thinking-off__rep0 | wrong | size 33: fail return value: 1/1 wrong, max abs err nan |
| desc_full | atax__L3__deepseek-ai_DeepSeek-V4-Flash__rep4 | wrong | size 7x13: fail y: 13/13 wrong, max abs err nan |
| desc_full | dot__L0__deepseek-ai_DeepSeek-V4-Flash__rep0 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_full | dot__L3__deepseek-ai_DeepSeek-V4-Flash__rep2 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_full | mvt__L0__deepseek-ai_DeepSeek-V4-Flash__rep1 | wrong | size 7: fail x1: 1/7 wrong, max abs err nan |
| desc_full | 3mm__L1__zai-org_GLM-5.3-Flash__rep4 | wrong | size 1x1x1x1x1: fail G: 1/1 wrong, max abs err nan |
| desc_plan | atax__L3__deepseek-ai_DeepSeek-V4-Flash__rep2 | wrong | size 7x13: fail y: 13/13 wrong, max abs err nan |
| desc_plan | dot__L0__deepseek-ai_DeepSeek-V4-Flash__rep0 | wrong | size 1: fail return value: 1/1 wrong, max abs err nan |
| desc_plan | dot__L1__deepseek-ai_DeepSeek-V4-Flash__rep2 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_plan | dot__L2__deepseek-ai_DeepSeek-V4-Flash__rep2 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_plan | nrm2__L1__deepseek-ai_DeepSeek-V4-Flash__rep4 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_plan | dot__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep2 | crash | The program crashed with SIGSEGV (sizes passed before the crash: none). |
| desc_thinking | dot__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | spmv__L3__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | wrong | size 1x1: fail y: 1/1 wrong, max abs err nan |
| desc_thinking | trmv__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | wrong | size 1: fail y: 1/1 wrong, max abs err nan |
| desc_thinking | dot__L0__deepseek-ai_DeepSeek-V4-Flash__rep3 | wrong | size 33: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | dot__L2__deepseek-ai_DeepSeek-V4-Flash__rep0 | wrong | size 33: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | dot__L3__deepseek-ai_DeepSeek-V4-Flash__rep0 | crash | The program crashed with SIGSEGV (sizes passed before the crash: none). |
| desc_thinking | dot__L3__deepseek-ai_DeepSeek-V4-Flash__rep3 | wrong | size 33: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | nrm2__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep4 | wrong | size 7: fail return value: 1/1 wrong, max abs err nan |

