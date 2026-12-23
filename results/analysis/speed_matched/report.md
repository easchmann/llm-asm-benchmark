# Speed against a matched reference

Speed of each variant against Claude Opus 5 (thinking) on the same cells. variant and Opus 5: geomean speedup over gcc -O3 -march=native of the variant and of Opus 5 on exactly the cells the variant passes (kernel, level, repeat; mean of log speedups within a kernel, then geomean over kernels). ratio: variant / Opus 5 with a paired 95% bootstrap interval over kernels (2000 resamples; none for fewer than 5 kernels). n/k/out: cells and kernels compared, and passing cells left out (no timed program at that size, for the variant or for Opus 5). all cells: the variant's speedup over all its passing cells.

Opus 5 over all its passing cells: 3.53 small, 2.41 large.

## small

| variant | n/k/out | variant | Opus 5 | ratio | all cells |
|---|---|---|---|---|---|
| Claude Opus 5 (no thinking) | 477/24/0 | 3.03 | 3.52 | 0.86 [0.77, 0.95] | 3.03 |
| Claude Opus 5.5 | 480/24/0 | 2.85 | 3.53 | 0.81 [0.71, 0.92] | 2.85 |
| MiMo-V2.6-Pro-RL | 470/24/0 | 2.70 | 3.53 | 0.77 [0.69, 0.84] | 2.70 |
| GLM-5.3-Flash (no reasoning) | 459/24/2 | 2.64 | 3.53 | 0.75 [0.67, 0.82] | 2.64 |
| Kimi-K3 | 479/24/0 | 2.47 | 3.53 | 0.70 [0.61, 0.79] | 2.47 |
| Kimi-K3.1-Pro | 480/24/0 | 2.31 | 3.53 | 0.65 [0.56, 0.75] | 2.31 |
| GLM-5.3-Flash | 400/24/2 | 1.92 | 3.53 | 0.54 [0.46, 0.63] | 1.92 |
| Nemotron-3-Ultra | 306/24/1 | 1.89 | 3.53 | 0.54 [0.44, 0.67] | 1.89 |
| Claude Sonnet 5.5 | 476/24/0 | 1.64 | 3.53 | 0.46 [0.36, 0.61] | 1.64 |
| Claude Haiku 5.5 | 479/24/0 | 1.57 | 3.53 | 0.44 [0.36, 0.55] | 1.57 |
| Claude Sonnet 5 (no thinking) | 466/24/0 | 1.40 | 3.52 | 0.40 [0.31, 0.51] | 1.40 |
| Claude Sonnet 5 | 480/24/0 | 1.36 | 3.53 | 0.39 [0.30, 0.50] | 1.36 |
| Nemotron-3-Ultra (no reasoning) | 65/17/0 | 1.21 | 3.26 | 0.37 [0.16, 0.69] | 1.21 |
| MiMo-V2.6-Pro-RL (no reasoning) | 326/24/1 | 1.20 | 3.61 | 0.33 [0.26, 0.43] | 1.20 |
| DeepSeek-V4-Flash (reasoning) | 462/24/2 | 1.17 | 3.52 | 0.33 [0.26, 0.43] | 1.17 |
| Qwen3.8-27B (reasoning) | 242/24/2 | 0.95 | 3.53 | 0.27 [0.19, 0.39] | 0.95 |
| DeepSeek-V4-Flash | 249/24/0 | 0.79 | 3.52 | 0.22 [0.16, 0.32] | 0.79 |
| Claude Haiku 4.5 (no thinking) | 315/24/2 | 0.73 | 3.53 | 0.21 [0.15, 0.29] | 0.73 |
| Qwen3.8-27B | 163/23/0 | 0.71 | 3.36 | 0.21 [0.16, 0.28] | 0.71 |
| Claude Haiku 4.5 | 438/24/1 | 0.71 | 3.52 | 0.20 [0.14, 0.30] | 0.71 |

## large

| variant | n/k/out | variant | Opus 5 | ratio | all cells |
|---|---|---|---|---|---|
| Claude Opus 5 (no thinking) | 477/24/0 | 2.15 | 2.41 | 0.89 [0.81, 0.96] | 2.15 |
| Claude Opus 5.5 | 480/24/0 | 2.09 | 2.41 | 0.87 [0.76, 0.96] | 2.09 |
| MiMo-V2.6-Pro-RL | 469/24/1 | 2.04 | 2.41 | 0.85 [0.77, 0.92] | 2.04 |
| GLM-5.3-Flash (no reasoning) | 460/24/1 | 2.04 | 2.41 | 0.84 [0.76, 0.93] | 2.04 |
| Kimi-K3 | 479/24/0 | 1.99 | 2.41 | 0.83 [0.74, 0.91] | 1.99 |
| Kimi-K3.1-Pro | 480/24/0 | 1.89 | 2.41 | 0.79 [0.69, 0.88] | 1.89 |
| GLM-5.3-Flash | 398/24/4 | 1.76 | 2.41 | 0.73 [0.64, 0.83] | 1.76 |
| Nemotron-3-Ultra | 303/24/4 | 1.76 | 2.43 | 0.73 [0.62, 0.85] | 1.76 |
| Claude Sonnet 5.5 | 476/24/0 | 1.46 | 2.41 | 0.61 [0.48, 0.76] | 1.46 |
| Claude Haiku 5.5 | 479/24/0 | 1.46 | 2.41 | 0.61 [0.48, 0.75] | 1.46 |
| Claude Sonnet 5 (no thinking) | 465/24/1 | 1.55 | 2.41 | 0.64 [0.50, 0.79] | 1.55 |
| Claude Sonnet 5 | 480/24/0 | 1.46 | 2.41 | 0.61 [0.46, 0.75] | 1.46 |
| Nemotron-3-Ultra (no reasoning) | 64/16/1 | 1.31 | 1.90 | 0.69 [0.51, 0.89] | 1.31 |
| MiMo-V2.6-Pro-RL (no reasoning) | 326/24/1 | 1.27 | 2.44 | 0.52 [0.41, 0.66] | 1.27 |
| DeepSeek-V4-Flash (reasoning) | 457/24/7 | 1.42 | 2.41 | 0.59 [0.46, 0.73] | 1.42 |
| Qwen3.8-27B (reasoning) | 240/24/4 | 1.25 | 2.42 | 0.52 [0.39, 0.67] | 1.25 |
| DeepSeek-V4-Flash | 248/24/1 | 0.89 | 2.42 | 0.37 [0.26, 0.53] | 0.89 |
| Claude Haiku 4.5 (no thinking) | 315/24/2 | 0.78 | 2.41 | 0.32 [0.23, 0.46] | 0.78 |
| Qwen3.8-27B | 162/23/1 | 0.86 | 2.30 | 0.37 [0.28, 0.49] | 0.86 |
| Claude Haiku 4.5 | 432/24/7 | 0.82 | 2.40 | 0.34 [0.25, 0.49] | 0.82 |
