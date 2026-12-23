A = desc_full, B = desc_refplan: 3360 cells answered in both, 0 only in A, 0 only in B

## Pass rate, B - A (95% CI, bootstrap over kernels)

| model | level | cells | first try A | first try B | B - A | after repair A | after repair B | B - A |
|---|---|---|---|---|---|---|---|---|
| all | all | 3360 | 48% | 60% | +13 pts [+9, +16] | 76% | 82% | +6 pts [+3, +9] |
| Qwen3.8-27B@reasoning-none | all | 480 | 9% | 6% | -3 pts [-7, +1] | 34% | 22% | -12 pts [-21, -4] |
| Qwen3.8-27B@reasoning-none | L0 | 120 | 11% | 8% | -3 pts [-10, +4] | 42% | 29% | -13 pts [-29, +2] |
| Qwen3.8-27B@reasoning-none | L1 | 120 | 10% | 6% | -4 pts [-11, +2] | 32% | 22% | -10 pts [-22, +1] |
| Qwen3.8-27B@reasoning-none | L2 | 120 | 10% | 6% | -4 pts [-11, +2] | 30% | 18% | -12 pts [-20, -3] |
| Qwen3.8-27B@reasoning-none | L3 | 120 | 4% | 3% | -1 pts [-5, +3] | 31% | 17% | -14 pts [-25, -2] |
| MiMo-V2.6-Pro-RL | all | 480 | 66% | 89% | +24 pts [+18, +29] | 98% | 100% | +2 pts [-0, +4] |
| MiMo-V2.6-Pro-RL | L0 | 120 | 68% | 88% | +20 pts [+9, +32] | 97% | 99% | +3 pts [-1, +7] |
| MiMo-V2.6-Pro-RL | L1 | 120 | 69% | 91% | +22 pts [+11, +34] | 99% | 100% | +1 pts [+0, +3] |
| MiMo-V2.6-Pro-RL | L2 | 120 | 62% | 88% | +26 pts [+18, +34] | 97% | 100% | +3 pts [+0, +7] |
| MiMo-V2.6-Pro-RL | L3 | 120 | 64% | 91% | +27 pts [+18, +35] | 99% | 99% | +0 pts [-3, +3] |
| DeepSeek-V4-Flash | all | 480 | 20% | 39% | +19 pts [+8, +30] | 52% | 70% | +19 pts [+11, +27] |
| DeepSeek-V4-Flash | L0 | 120 | 24% | 39% | +15 pts [+6, +24] | 60% | 67% | +7 pts [-3, +17] |
| DeepSeek-V4-Flash | L1 | 120 | 18% | 38% | +21 pts [+9, +32] | 52% | 73% | +22 pts [+11, +32] |
| DeepSeek-V4-Flash | L2 | 120 | 16% | 38% | +22 pts [+6, +38] | 43% | 71% | +28 pts [+13, +41] |
| DeepSeek-V4-Flash | L3 | 120 | 22% | 41% | +18 pts [+4, +32] | 52% | 71% | +18 pts [+7, +30] |
| Kimi-K3 | all | 480 | 87% | 96% | +9 pts [+6, +12] | 100% | 100% | +0 pts [+0, +1] |
| Kimi-K3 | L0 | 120 | 82% | 96% | +13 pts [+7, +19] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3 | L1 | 120 | 87% | 97% | +10 pts [+3, +17] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3 | L2 | 120 | 92% | 95% | +2 pts [-3, +7] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3 | L3 | 120 | 87% | 98% | +12 pts [+5, +18] | 99% | 100% | +1 pts [+0, +3] |
| Kimi-K3.1-Pro | all | 480 | 98% | 100% | +1 pts [+0, +3] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L0 | 120 | 99% | 100% | +1 pts [+0, +3] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L1 | 120 | 99% | 100% | +1 pts [+0, +3] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L2 | 120 | 96% | 99% | +3 pts [+0, +7] | 100% | 100% | +0 pts [+0, +0] |
| Kimi-K3.1-Pro | L3 | 120 | 99% | 99% | +0 pts [-3, +3] | 100% | 100% | +0 pts [+0, +0] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | all | 480 | 21% | 43% | +22 pts [+12, +32] | 64% | 85% | +21 pts [+13, +28] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L0 | 120 | 28% | 42% | +14 pts [+3, +26] | 72% | 86% | +14 pts [+3, +25] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L1 | 120 | 17% | 45% | +28 pts [+15, +41] | 64% | 89% | +25 pts [+14, +37] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L2 | 120 | 19% | 47% | +28 pts [+12, +42] | 61% | 87% | +26 pts [+13, +38] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | L3 | 120 | 20% | 38% | +18 pts [+6, +31] | 59% | 78% | +18 pts [+5, +32] |
| GLM-5.3-Flash | all | 480 | 32% | 49% | +17 pts [+9, +26] | 84% | 97% | +13 pts [+9, +18] |
| GLM-5.3-Flash | L0 | 120 | 29% | 52% | +23 pts [+13, +34] | 83% | 98% | +15 pts [+8, +22] |
| GLM-5.3-Flash | L1 | 120 | 29% | 48% | +18 pts [+6, +32] | 85% | 98% | +13 pts [+6, +22] |
| GLM-5.3-Flash | L2 | 120 | 30% | 45% | +15 pts [+2, +29] | 80% | 94% | +14 pts [+5, +24] |
| GLM-5.3-Flash | L3 | 120 | 39% | 50% | +11 pts [+1, +21] | 87% | 96% | +9 pts [+3, +17] |
| all | L0 | 840 | 49% | 61% | +12 pts [+8, +16] | 79% | 83% | +4 pts [+0, +7] |
| all | L1 | 840 | 47% | 61% | +14 pts [+10, +18] | 76% | 83% | +7 pts [+4, +11] |
| all | L2 | 840 | 47% | 60% | +13 pts [+8, +18] | 73% | 81% | +8 pts [+5, +12] |
| all | L3 | 840 | 48% | 60% | +12 pts [+9, +16] | 75% | 80% | +5 pts [+1, +8] |

## First try: pass and failure types (share of cells)

| model | run | cells | pass | assembler error | crash or timeout | ABI or memory violation | wrong values, larger sizes only | wrong values, all sizes | other (link, unfinished) |
|---|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_full | 480 | 9% | 62% | 12% | 5% | 3% | 7% | 2% |
| Qwen3.8-27B@reasoning-none | desc_refplan | 480 | 6% | 79% | 7% | 2% | 1% | 2% | 3% |
| MiMo-V2.6-Pro-RL | desc_full | 480 | 66% | 8% | 7% | 4% | 12% | 3% | 0% |
| MiMo-V2.6-Pro-RL | desc_refplan | 480 | 89% | 5% | 1% | 1% | 2% | 1% | 0% |
| DeepSeek-V4-Flash | desc_full | 480 | 20% | 38% | 19% | 8% | 7% | 4% | 3% |
| DeepSeek-V4-Flash | desc_refplan | 480 | 39% | 26% | 13% | 6% | 7% | 5% | 4% |
| Kimi-K3 | desc_full | 480 | 87% | 4% | 1% | 1% | 6% | 1% | 0% |
| Kimi-K3 | desc_refplan | 480 | 96% | 2% | 0% | 0% | 0% | 1% | 0% |
| Kimi-K3.1-Pro | desc_full | 480 | 98% | 0% | 0% | 0% | 1% | 0% | 0% |
| Kimi-K3.1-Pro | desc_refplan | 480 | 100% | 0% | 0% | 0% | 0% | 0% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | 480 | 21% | 36% | 14% | 2% | 13% | 12% | 1% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_refplan | 480 | 43% | 38% | 4% | 2% | 5% | 7% | 0% |
| GLM-5.3-Flash | desc_full | 480 | 32% | 20% | 13% | 5% | 19% | 10% | 1% |
| GLM-5.3-Flash | desc_refplan | 480 | 49% | 26% | 5% | 2% | 11% | 7% | 0% |
| all | desc_full | 3360 | 48% | 24% | 9% | 4% | 9% | 5% | 1% |
| all | desc_refplan | 3360 | 60% | 25% | 4% | 2% | 4% | 3% | 1% |

## Cost and time per cell (all rounds, the model's own plan call included)

| model | run | cells | calls per cell | cost per cell | of which plan | s per cell | of which plan | cost per solved cell |
|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_full | 480 | 3.42 | $0.0017 | - | 71 | - | $0.0049 |
| Qwen3.8-27B@reasoning-none | desc_refplan | 480 | 4.38 | $0.0024 | - | 73 | - | $0.0111 |
| MiMo-V2.6-Pro-RL | desc_full | 480 | 1.39 | $0.0167 | - | 400 | - | $0.0171 |
| MiMo-V2.6-Pro-RL | desc_refplan | 480 | 1.11 | $0.0055 | - | 97 | - | $0.0056 |
| DeepSeek-V4-Flash | desc_full | 480 | 2.79 | $0.0076 | - | 13 | - | $0.0147 |
| DeepSeek-V4-Flash | desc_refplan | 480 | 2.27 | $0.0064 | - | 9 | - | $0.0090 |
| Kimi-K3 | desc_full | 480 | 1.14 | $0.0934 | - | 308 | - | $0.0936 |
| Kimi-K3 | desc_refplan | 480 | 1.04 | $0.0445 | - | 149 | - | $0.0445 |
| Kimi-K3.1-Pro | desc_full | 480 | 1.02 | $0.0777 | - | 184 | - | $0.0777 |
| Kimi-K3.1-Pro | desc_refplan | 480 | 1.00 | $0.0473 | - | 118 | - | $0.0473 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | 480 | 2.45 | $0.0237 | - | 104 | - | $0.0370 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_refplan | 480 | 1.95 | $0.0140 | - | 61 | - | $0.0165 |
| GLM-5.3-Flash | desc_full | 480 | 2.08 | $0.0061 | - | 169 | - | $0.0073 |
| GLM-5.3-Flash | desc_refplan | 480 | 1.73 | $0.0027 | - | 86 | - | $0.0028 |

## Plans

| model | run | plans | with code | cut off (length) | mean chars | first try: plan without code | first try: plan with code |
|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_refplan | 480 | 0% | 0% | 1392 | 6% | - |
| MiMo-V2.6-Pro-RL | desc_refplan | 480 | 0% | 0% | 1392 | 89% | - |
| DeepSeek-V4-Flash | desc_refplan | 480 | 0% | 0% | 1392 | 39% | - |
| Kimi-K3 | desc_refplan | 480 | 0% | 0% | 1392 | 96% | - |
| Kimi-K3.1-Pro | desc_refplan | 480 | 0% | 0% | 1392 | 100% | - |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_refplan | 480 | 0% | 0% | 1392 | 43% | - |
| GLM-5.3-Flash | desc_refplan | 480 | 0% | 0% | 1392 | 49% | - |

