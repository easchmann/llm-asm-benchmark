A = desc_full, B = desc_plan: 3360 cells answered in both, 0 only in A, 0 only in B

## Pass rate, B - A (95% CI, bootstrap over kernels)

| model | level | cells | first try A | first try B | B - A | after repair A | after repair B | B - A |
|---|---|---|---|---|---|---|---|---|
| all | all | 3360 | 48% | 49% | +2 pts [-1, +4] | 76% | 73% | -3 pts [-4, -1] |
| Qwen3.8-27B@reasoning-none | all | 480 | 9% | 5% | -4 pts [-7, -2] | 34% | 16% | -18 pts [-24, -12] |
| Qwen3.8-27B@reasoning-none | L0 | 120 | 11% | 3% | -8 pts [-12, -2] | 42% | 19% | -23 pts [-35, -10] |
| Qwen3.8-27B@reasoning-none | L1 | 120 | 10% | 3% | -7 pts [-13, -2] | 32% | 13% | -19 pts [-28, -9] |
| Qwen3.8-27B@reasoning-none | L2 | 120 | 10% | 5% | -5 pts [-11, +1] | 30% | 13% | -17 pts [-25, -9] |
| Qwen3.8-27B@reasoning-none | L3 | 120 | 4% | 7% | +2 pts [-2, +8] | 31% | 17% | -14 pts [-24, -5] |
| MiMo-V2.6-Pro-RL | all | 480 | 66% | 78% | +12 pts [+5, +19] | 98% | 100% | +2 pts [+0, +4] |
| MiMo-V2.6-Pro-RL | L0 | 120 | 68% | 77% | +9 pts [-3, +22] | 97% | 100% | +3 pts [+0, +7] |
| MiMo-V2.6-Pro-RL | L1 | 120 | 69% | 81% | +12 pts [+2, +21] | 99% | 100% | +1 pts [+0, +3] |
| MiMo-V2.6-Pro-RL | L2 | 120 | 62% | 77% | +14 pts [+4, +26] | 97% | 100% | +3 pts [+0, +7] |
| MiMo-V2.6-Pro-RL | L3 | 120 | 64% | 78% | +13 pts [+3, +23] | 99% | 98% | -1 pts [-3, +2] |
| DeepSeek-V4-Flash | all | 480 | 20% | 19% | -1 pts [-7, +3] | 52% | 49% | -3 pts [-10, +4] |
| DeepSeek-V4-Flash | L0 | 120 | 24% | 23% | -1 pts [-12, +9] | 60% | 51% | -9 pts [-21, +2] |
| DeepSeek-V4-Flash | L1 | 120 | 18% | 17% | -1 pts [-7, +6] | 52% | 52% | +0 pts [-12, +12] |
| DeepSeek-V4-Flash | L2 | 120 | 16% | 18% | +2 pts [-9, +14] | 43% | 45% | +2 pts [-12, +16] |
| DeepSeek-V4-Flash | L3 | 120 | 22% | 16% | -7 pts [-18, +3] | 52% | 48% | -4 pts [-12, +5] |
| Kimi-K3 | all | 480 | 87% | 90% | +3 pts [-2, +7] | 100% | 100% | +0 pts [-1, +1] |
| Kimi-K3 | L0 | 120 | 82% | 92% | +9 pts [+1, +17] | 100% | 99% | -1 pts [-3, +0] |
| Kimi-K3 | L1 | 120 | 87% | 92% | +5 pts [-3, +13] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3 | L2 | 120 | 92% | 85% | -8 pts [-15, +0] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3 | L3 | 120 | 87% | 91% | +4 pts [-2, +11] | 99% | 100% | +1 pts [+0, +3] |
| Kimi-K3.1-Pro | all | 480 | 98% | 98% | +0 pts [-3, +2] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L0 | 120 | 99% | 98% | -2 pts [-6, +2] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L1 | 120 | 99% | 98% | -1 pts [-5, +3] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L2 | 120 | 96% | 99% | +3 pts [+0, +7] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L3 | 120 | 99% | 98% | -1 pts [-5, +3] | 100% | 100% | +0 pts [+0, +0] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | all | 480 | 21% | 26% | +6 pts [-1, +12] | 64% | 66% | +2 pts [-5, +9] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L0 | 120 | 28% | 26% | -2 pts [-13, +9] | 72% | 70% | -2 pts [-14, +10] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L1 | 120 | 17% | 31% | +14 pts [+2, +27] | 64% | 62% | -2 pts [-12, +8] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L2 | 120 | 19% | 22% | +2 pts [-8, +13] | 61% | 62% | +1 pts [-12, +13] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L3 | 120 | 20% | 28% | +8 pts [-2, +18] | 59% | 70% | +11 pts [+1, +20] |
| GLM-5.3-Flash | all | 480 | 32% | 28% | -4 pts [-11, +3] | 84% | 83% | -1 pts [-6, +4] |
| GLM-5.3-Flash | L0 | 120 | 29% | 34% | +5 pts [-3, +13] | 83% | 81% | -3 pts [-11, +6] |
| GLM-5.3-Flash | L1 | 120 | 29% | 28% | -1 pts [-14, +12] | 85% | 84% | -1 pts [-10, +8] |
| GLM-5.3-Flash | L2 | 120 | 30% | 27% | -3 pts [-16, +9] | 80% | 81% | +1 pts [-8, +9] |
| GLM-5.3-Flash | L3 | 120 | 39% | 23% | -16 pts [-29, -3] | 87% | 85% | -2 pts [-9, +6] |
| all | L0 | 840 | 49% | 50% | +2 pts [-2, +5] | 79% | 74% | -5 pts [-7, -2] |
| all | L1 | 840 | 47% | 50% | +3 pts [+0, +6] | 76% | 73% | -3 pts [-6, -0] |
| all | L2 | 840 | 47% | 48% | +1 pts [-3, +4] | 73% | 72% | -1 pts [-5, +2] |
| all | L3 | 840 | 48% | 49% | +1 pts [-3, +4] | 75% | 74% | -1 pts [-4, +1] |

## First try: pass and failure types (share of cells)

| model | run | cells | pass | assembler error | crash or timeout | ABI or memory violation | wrong values, larger sizes only | wrong values, all sizes | other (link, unfinished) |
|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_full | 480 | 9% | 62% | 12% | 5% | 3% | 7% | 2% |
| Qwen3.8-27B@reasoning-none | desc_plan | 480 | 5% | 80% | 5% | 2% | 3% | 3% | 2% |
| MiMo-V2.6-Pro-RL | desc_full | 480 | 66% | 8% | 7% | 4% | 12% | 3% | 0% |
| MiMo-V2.6-Pro-RL | desc_plan | 480 | 78% | 9% | 4% | 1% | 6% | 1% | 0% |
| DeepSeek-V4-Flash | desc_full | 480 | 20% | 38% | 19% | 8% | 7% | 4% | 3% |
| DeepSeek-V4-Flash | desc_plan | 480 | 19% | 38% | 21% | 4% | 10% | 6% | 2% |
| Kimi-K3 | desc_full | 480 | 87% | 4% | 1% | 1% | 6% | 1% | 0% |
| Kimi-K3 | desc_plan | 480 | 90% | 3% | 2% | 0% | 4% | 1% | 0% |
| Kimi-K3.1-Pro | desc_full | 480 | 98% | 0% | 0% | 0% | 1% | 0% | 0% |
| Kimi-K3.1-Pro | desc_plan | 480 | 98% | 1% | 0% | 0% | 1% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | 480 | 21% | 36% | 14% | 2% | 13% | 12% | 1% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_plan | 480 | 26% | 47% | 11% | 2% | 7% | 4% | 2% |
| GLM-5.3-Flash | desc_full | 480 | 32% | 20% | 13% | 5% | 19% | 10% | 1% |
| GLM-5.3-Flash | desc_plan | 480 | 28% | 25% | 14% | 4% | 18% | 9% | 1% |
| all | desc_full | 3360 | 48% | 24% | 9% | 4% | 9% | 5% | 1% |
| all | desc_plan | 3360 | 49% | 29% | 8% | 2% | 7% | 4% | 1% |

## Cost and time per cell (all rounds, the model's own plan call included)

| model | run | cells | calls per cell | cost per cell | of which plan | s per cell | of which plan | cost per solved cell |
|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_full | 480 | 3.42 | $0.0017 | - | 71 | - | $0.0049 |
| Qwen3.8-27B@reasoning-none | desc_plan | 480 | 5.37 | $0.0038 | $0.0006 | 114 | 28 | $0.0246 |
| MiMo-V2.6-Pro-RL | desc_full | 480 | 1.39 | $0.0167 | - | 400 | - | $0.0171 |
| MiMo-V2.6-Pro-RL | desc_plan | 480 | 2.25 | $0.0210 | $0.0111 | 373 | 198 | $0.0211 |
| DeepSeek-V4-Flash | desc_full | 480 | 2.79 | $0.0076 | - | 13 | - | $0.0147 |
| DeepSeek-V4-Flash | desc_plan | 480 | 3.72 | $0.0136 | $0.0034 | 19 | 6 | $0.0279 |
| Kimi-K3 | desc_full | 480 | 1.14 | $0.0934 | - | 308 | - | $0.0936 |
| Kimi-K3 | desc_plan | 480 | 2.11 | $0.1826 | $0.1160 | 570 | 375 | $0.1830 |
| Kimi-K3.1-Pro | desc_full | 480 | 1.02 | $0.0777 | - | 184 | - | $0.0777 |
| Kimi-K3.1-Pro | desc_plan | 480 | 2.02 | $0.1524 | $0.0990 | 372 | 243 | $0.1524 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | 480 | 2.45 | $0.0237 | - | 104 | - | $0.0370 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_plan | 480 | 3.52 | $0.0285 | $0.0094 | 109 | 39 | $0.0432 |
| GLM-5.3-Flash | desc_full | 480 | 2.08 | $0.0061 | - | 169 | - | $0.0073 |
| GLM-5.3-Flash | desc_plan | 480 | 3.16 | $0.0079 | $0.0021 | 213 | 62 | $0.0095 |

## Plans

| model | run | plans | with code | cut off (length) | mean chars | first try: plan without code | first try: plan with code |
|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_plan | 480 | 4% | 0% | 11818 | 5% | 0% |
| MiMo-V2.6-Pro-RL | desc_plan | 480 | 5% | 0% | 11331 | 78% | 83% |
| DeepSeek-V4-Flash | desc_plan | 480 | 12% | 0% | 6722 | 18% | 21% |
| Kimi-K3 | desc_plan | 480 | 0% | 0% | 7603 | 90% | - |
| Kimi-K3.1-Pro | desc_plan | 480 | 0% | 0% | 5174 | 98% | - |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_plan | 480 | 16% | 0% | 5078 | 27% | 23% |
| GLM-5.3-Flash | desc_plan | 480 | 0% | 0% | 7601 | 28% | 0% |

