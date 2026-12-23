# Pass rates without a plan, with the model's own plan and with the teacher plan

Visible tests, on the 3360 cells answered in all three runs. Differences to no plan in points with 95% bootstrap intervals over kernels (paired by cell). Half-up rounding.

| model | | no plan | own plan | own - none | teacher plan | teacher - none |
|---|---|---|---|---|---|---|
| Qwen3.8-27B | first | 9 | 5 | -4.2 [-6.9, -1.7] | 6 | -3.1 [-7.3, +0.6] |
| Qwen3.8-27B | repair | 34 | 16 | -18.3 [-24.4, -12.1] | 22 | -12.3 [-20.8, -3.8] |
| DeepSeek-V4-Flash | first | 20 | 19 | -1.5 [-6.9, +3.3] | 39 | +19.0 [+7.9, +29.8] |
| DeepSeek-V4-Flash | repair | 52 | 49 | -2.9 [-10.2, +4.2] | 70 | +18.5 [+10.6, +26.9] |
| Nemotron-3-Ultra | first | 21 | 26 | +5.6 [-0.6, +11.9] | 43 | +22.1 [+12.1, +31.9] |
| Nemotron-3-Ultra | repair | 64 | 66 | +2.1 [-5.4, +9.2] | 85 | +20.8 [+13.3, +28.3] |
| GLM-5.3-Flash | first | 32 | 28 | -3.8 [-10.8, +2.9] | 49 | +16.9 [+8.5, +26.0] |
| GLM-5.3-Flash | repair | 84 | 83 | -1.0 [-6.5, +3.5] | 97 | +12.9 [+8.8, +17.9] |
| MiMo-V2.6-Pro-RL | first | 66 | 78 | +12.1 [+5.0, +18.8] | 89 | +23.5 [+18.1, +29.0] |
| MiMo-V2.6-Pro-RL | repair | 98 | 100 | +1.7 [+0.0, +4.0] | 100 | +1.7 [-0.2, +4.0] |
| Kimi-K3 | first | 87 | 90 | +2.7 [-1.7, +6.7] | 96 | +9.4 [+6.5, +12.3] |
| Kimi-K3 | repair | 100 | 100 | +0.0 [-0.6, +0.6] | 100 | +0.2 [+0.0, +0.6] |
| Kimi-K3.1-Pro | first | 98 | 98 | +0.0 [-2.5, +1.9] | 100 | +1.3 [+0.2, +2.5] |
| Kimi-K3.1-Pro | repair | 100 | 100 | +0.0 [+0.0, +0.0] | 100 | +0.0 [+0.0, +0.0] |
| all | first | 48 | 49 | +1.6 [-0.8, +4.0] | 60 | +12.7 [+9.5, +16.4] |
| all | repair | 76 | 73 | -2.6 [-4.3, -1.1] | 82 | +6.0 [+3.5, +8.6] |
