## Variants

| run | model | base model | underlying model | cells | no answer | reasoning tokens per call | reasoning |
|---|---|---|---|---|---|---|---|
| desc_full | Qwen/Qwen3.8-27B@reasoning-none | Qwen/Qwen3.8-27B | hosted_vllm/Qwen/Qwen3.8-27B | 480 | 0 | 0 | off |
| desc_full | XiaomiMiMo/MiMo-V2.6-Pro-RL | XiaomiMiMo/MiMo-V2.6-Pro-RL | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL | 480 | 0 | 22628 | on |
| desc_full | deepseek-ai/DeepSeek-V4-Flash | deepseek-ai/DeepSeek-V4-Flash | hosted_vllm/deepseek-ai/DeepSeek-V4-Flash | 480 | 0 | 0 | off |
| desc_full | moonshotai/Kimi-K3 | moonshotai/Kimi-K3 | litellm_proxy/kimi-k3 | 480 | 0 | 6619 | on |
| desc_full | moonshotai/Kimi-K3.1-Pro | moonshotai/Kimi-K3.1-Pro | litellm_proxy/kimi-k3.1-pro | 480 | 0 | 6329 | on |
| desc_full | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 0 | 8950 | on |
| desc_full | zai-org/GLM-5.3-Flash | zai-org/GLM-5.3-Flash | hosted_vllm/zai-org/GLM-5.3-Flash | 480 | 0 | 3778 | on |
| desc_thinking | Qwen/Qwen3.8-27B@reasoning-low | Qwen/Qwen3.8-27B | hosted_vllm/Qwen/Qwen3.8-27B | 480 | 9 | 8617 | on |
| desc_thinking | Qwen/Qwen3.8-27B@reasoning-none | Qwen/Qwen3.8-27B | hosted_vllm/Qwen/Qwen3.8-27B | 480 | 0 | 0 | off |
| desc_thinking | XiaomiMiMo/MiMo-V2.6-Pro-RL | XiaomiMiMo/MiMo-V2.6-Pro-RL | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL | 96 | 0 | 23743 | on |
| desc_thinking | XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none | XiaomiMiMo/MiMo-V2.6-Pro-RL | hosted_vllm/XiaomiMiMo/MiMo-V2.6-Pro-RL | 480 | 0 | 0 | off |
| desc_thinking | deepseek-ai/DeepSeek-V4-Flash | deepseek-ai/DeepSeek-V4-Flash | hosted_vllm/deepseek-ai/DeepSeek-V4-Flash | 480 | 0 | 0 | off |
| desc_thinking | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium | deepseek-ai/DeepSeek-V4-Flash | hosted_vllm/deepseek-ai/DeepSeek-V4-Flash | 480 | 0 | 9300 | on |
| desc_thinking | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 96 | 0 | 9121 | on |
| desc_thinking | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | hosted_vllm/nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | 480 | 0 | 0 | off |
| desc_thinking | zai-org/GLM-5.3-Flash | zai-org/GLM-5.3-Flash | hosted_vllm/zai-org/GLM-5.3-Flash | 96 | 0 | 7163 | on |
| desc_thinking | zai-org/GLM-5.3-Flash@reasoning-none | zai-org/GLM-5.3-Flash | hosted_vllm/zai-org/GLM-5.3-Flash | 480 | 0 | 39067 | on |

## Same variant in two runs, later - earlier (drift check, 95% CI, bootstrap over kernels)

| model | earlier | later | cells | first try earlier | first try later | later - earlier | after repair earlier | after repair later | later - earlier |
|---|---|---|---|---|---|---|---|---|---|
| deepseek-ai/DeepSeek-V4-Flash | desc_full | desc_thinking | 480 | 20% | 19% | -1 pts [-5, +3] | 52% | 55% | +3 pts [-2, +8] |
| zai-org/GLM-5.3-Flash | desc_full | desc_thinking | 96 | 33% | 32% | -1 pts [-9, +7] | 85% | 90% | +4 pts [-6, +14] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL | desc_full | desc_thinking | 96 | 61% | 65% | +3 pts [-8, +14] | 97% | 100% | +3 pts [+0, +7] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | desc_thinking | 96 | 23% | 32% | +9 pts [-1, +20] | 57% | 68% | +10 pts [+1, +20] |
| Qwen/Qwen3.8-27B@reasoning-none | desc_full | desc_thinking | 480 | 9% | 11% | +2 pts [-1, +6] | 34% | 31% | -3 pts [-9, +3] |

## Pass rate, on - off (95% CI, bootstrap over kernels)

| off | on | level | cells | first try off | first try on | on - off | after repair off | after repair on | on - off |
|---|---|---|---|---|---|---|---|---|---|
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | all | 471 | 9% | 8% | -0 pts [-5, +4] | 34% | 52% | +17 pts [+8, +28] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L0 | 119 | 11% | 8% | -3 pts [-10, +4] | 43% | 55% | +12 pts [-1, +24] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L1 | 117 | 10% | 8% | -3 pts [-11, +6] | 32% | 44% | +12 pts [-4, +30] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L2 | 118 | 10% | 8% | -2 pts [-9, +6] | 31% | 55% | +25 pts [+13, +36] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L3 | 117 | 4% | 10% | +6 pts [-1, +14] | 32% | 53% | +21 pts [+9, +34] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | all | 471 | 11% | 8% | -3 pts [-8, +4] | 31% | 52% | +20 pts [+12, +29] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L0 | 119 | 12% | 8% | -4 pts [-11, +3] | 31% | 55% | +24 pts [+13, +34] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L1 | 117 | 12% | 8% | -4 pts [-13, +4] | 36% | 44% | +9 pts [-8, +26] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L2 | 118 | 10% | 8% | -2 pts [-10, +6] | 29% | 55% | +26 pts [+15, +36] |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | L3 | 117 | 10% | 10% | +0 pts [-8, +8] | 30% | 53% | +23 pts [+12, +35] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | all | 480 | 12% | 66% | +54 pts [+47, +60] | 68% | 98% | +30 pts [+23, +37] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | L0 | 120 | 13% | 68% | +54 pts [+42, +66] | 72% | 97% | +24 pts [+13, +35] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | L1 | 120 | 11% | 69% | +58 pts [+48, +68] | 66% | 99% | +33 pts [+23, +44] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | L2 | 120 | 14% | 62% | +48 pts [+39, +57] | 73% | 97% | +23 pts [+15, +32] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | L3 | 120 | 10% | 64% | +54 pts [+42, +65] | 61% | 99% | +38 pts [+28, +48] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | all | 96 | 12% | 65% | +52 pts [+41, +62] | 73% | 100% | +27 pts [+18, +38] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | L0 | 48 | 19% | 67% | +48 pts [+31, +65] | 81% | 100% | +19 pts [+6, +33] |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | L3 | 48 | 6% | 62% | +56 pts [+38, +75] | 65% | 100% | +35 pts [+23, +48] |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | all | 480 | 20% | 57% | +37 pts [+33, +42] | 52% | 97% | +45 pts [+38, +52] |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L0 | 120 | 24% | 60% | +36 pts [+24, +48] | 60% | 98% | +38 pts [+29, +47] |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L1 | 120 | 18% | 53% | +36 pts [+27, +44] | 52% | 97% | +45 pts [+36, +55] |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L2 | 120 | 16% | 55% | +39 pts [+27, +52] | 43% | 97% | +53 pts [+42, +65] |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L3 | 120 | 22% | 61% | +38 pts [+29, +48] | 52% | 96% | +43 pts [+33, +53] |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | all | 480 | 19% | 57% | +38 pts [+32, +45] | 55% | 97% | +42 pts [+34, +50] |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L0 | 120 | 22% | 60% | +38 pts [+27, +49] | 58% | 98% | +39 pts [+31, +48] |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L1 | 120 | 17% | 53% | +37 pts [+23, +48] | 54% | 97% | +43 pts [+32, +53] |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L2 | 120 | 17% | 55% | +38 pts [+28, +50] | 52% | 97% | +44 pts [+36, +52] |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L3 | 120 | 21% | 61% | +40 pts [+29, +50] | 55% | 96% | +41 pts [+27, +55] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | all | 480 | 3% | 21% | +18 pts [+12, +23] | 14% | 64% | +50 pts [+45, +55] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | L0 | 120 | 7% | 28% | +21 pts [+12, +29] | 18% | 72% | +54 pts [+46, +62] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | L1 | 120 | 2% | 17% | +14 pts [+8, +22] | 18% | 64% | +47 pts [+36, +57] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | L2 | 120 | 2% | 19% | +18 pts [+10, +26] | 8% | 61% | +52 pts [+43, +62] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | L3 | 120 | 2% | 20% | +18 pts [+9, +27] | 11% | 59% | +48 pts [+37, +59] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | all | 96 | 6% | 32% | +26 pts [+17, +36] | 16% | 68% | +52 pts [+42, +62] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | L0 | 48 | 8% | 42% | +33 pts [+21, +46] | 19% | 69% | +50 pts [+33, +67] |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | L3 | 48 | 4% | 23% | +19 pts [+4, +33] | 12% | 67% | +54 pts [+38, +71] |

## First try: pass and failure types (share of cells)

| variant | reasoning | cells | pass | assembler error | crash or timeout | ABI or memory violation | wrong values, larger sizes only | wrong values, all sizes | other (link, unfinished) |
|---|---|---|---|---|---|---|---|---|---|
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | off | 471 | 9% | 62% | 12% | 5% | 3% | 7% | 2% |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 8% | 75% | 7% | 2% | 3% | 3% | 1% |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | off | 471 | 11% | 63% | 12% | 4% | 2% | 6% | 2% |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 8% | 75% | 7% | 2% | 3% | 3% | 1% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 480 | 12% | 46% | 11% | 6% | 9% | 7% | 9% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | on | 480 | 66% | 8% | 7% | 4% | 12% | 3% | 0% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 96 | 12% | 45% | 12% | 9% | 11% | 3% | 6% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | on | 96 | 65% | 10% | 9% | 1% | 12% | 2% | 0% |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | off | 480 | 20% | 38% | 19% | 8% | 7% | 4% | 3% |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 57% | 18% | 9% | 4% | 7% | 3% | 1% |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | off | 480 | 19% | 37% | 22% | 8% | 8% | 4% | 2% |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 57% | 18% | 9% | 4% | 7% | 3% | 1% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 480 | 3% | 62% | 15% | 3% | 5% | 5% | 6% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | on | 480 | 21% | 36% | 14% | 2% | 13% | 12% | 1% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 96 | 6% | 69% | 5% | 3% | 9% | 2% | 5% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | on | 96 | 32% | 30% | 8% | 3% | 12% | 11% | 2% |

## After repair: pass and failure types (share of cells)

| variant | reasoning | cells | pass | assembler error | crash or timeout | ABI or memory violation | wrong values, larger sizes only | wrong values, all sizes | other (link, unfinished) |
|---|---|---|---|---|---|---|---|---|---|
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | off | 471 | 34% | 25% | 20% | 2% | 5% | 12% | 1% |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 52% | 7% | 17% | 2% | 9% | 7% | 6% |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | off | 471 | 31% | 28% | 22% | 5% | 4% | 9% | 1% |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 52% | 7% | 17% | 2% | 9% | 7% | 6% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 480 | 68% | 4% | 10% | 4% | 9% | 5% | 1% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | on | 480 | 98% | 0% | 1% | 0% | 1% | 0% | 0% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 96 | 73% | 3% | 6% | 3% | 8% | 4% | 2% |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | on | 96 | 100% | 0% | 0% | 0% | 0% | 0% | 0% |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | off | 480 | 52% | 8% | 16% | 7% | 9% | 8% | 0% |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 97% | 0% | 2% | 0% | 0% | 0% | 0% |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | off | 480 | 55% | 7% | 16% | 7% | 10% | 5% | 0% |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 97% | 0% | 2% | 0% | 0% | 0% | 0% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 480 | 14% | 23% | 35% | 4% | 12% | 11% | 0% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | on | 480 | 64% | 3% | 10% | 1% | 9% | 12% | 0% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 96 | 16% | 25% | 26% | 4% | 18% | 11% | 0% |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | on | 96 | 68% | 2% | 10% | 0% | 6% | 14% | 0% |

## Tokens, time and cost per cell (all rounds)

| variant | reasoning | cells | calls per cell | reasoning tokens | completion tokens | s per cell | slowest call s | calls >= 600 s | cost per cell | cost per solved cell |
|---|---|---|---|---|---|---|---|---|---|---|
| Qwen/Qwen3.8-27B@reasoning-none (desc_full) | off | 471 | 3.42 | 0 | 7845 | 71 | 194 | 0 | $0.0016 | $0.0048 |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 3.65 | 32159 | 37237 | 286 | 389 | 0 | $0.0054 | $0.0105 |
| Qwen/Qwen3.8-27B@reasoning-none (desc_thinking) | off | 471 | 3.41 | 0 | 8038 | 64 | 181 | 0 | $0.0017 | $0.0053 |
| Qwen/Qwen3.8-27B@reasoning-low (desc_thinking) | on | 471 | 3.65 | 32159 | 37237 | 286 | 389 | 0 | $0.0054 | $0.0105 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 480 | 3.12 | 0 | 13097 | 135 | 1442 | 5 | $0.0066 | $0.0097 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_full) | on | 480 | 1.39 | 31396 | 34276 | 400 | 1720 | 38 | $0.0167 | $0.0171 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | off | 96 | 3.05 | 0 | 11979 | 121 | 392 | 0 | $0.0061 | $0.0083 |
| XiaomiMiMo/MiMo-V2.6-Pro-RL (desc_thinking) | on | 96 | 1.43 | 33883 | 36828 | 310 | 1427 | 3 | $0.0180 | $0.0180 |
| deepseek-ai/DeepSeek-V4-Flash (desc_full) | off | 480 | 2.79 | 0 | 4955 | 13 | 100 | 0 | $0.0076 | $0.0147 |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 1.52 | 14144 | 16082 | 42 | 110 | 0 | $0.0243 | $0.0252 |
| deepseek-ai/DeepSeek-V4-Flash (desc_thinking) | off | 480 | 2.71 | 0 | 4606 | 10 | 43 | 0 | $0.0071 | $0.0129 |
| deepseek-ai/DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | on | 480 | 1.52 | 14144 | 16082 | 42 | 110 | 0 | $0.0243 | $0.0252 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 480 | 3.20 | 0 | 7490 | 28 | 78 | 0 | $0.0070 | $0.0519 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | on | 480 | 2.45 | 21927 | 26462 | 104 | 624 | 1 | $0.0237 | $0.0370 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | off | 96 | 3.10 | 0 | 7545 | 27 | 64 | 0 | $0.0071 | $0.0452 |
| nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | on | 96 | 2.26 | 20617 | 24718 | 83 | 200 | 0 | $0.0221 | $0.0326 |

