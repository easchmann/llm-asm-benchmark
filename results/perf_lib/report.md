## Setup

| host | core | NUMA node | CPU | microcode | kernel | gcc | clang | THP | boost | governor |
|---|---|---|---|---|---|---|---|---|---|---|
| supercomp01a.r-ccs27.riken.jp | 20 | 1 | AMD EPYC 7302 16-Core Processor | 0x830107c | 6.12.0-211.69.1.el10_2.x86_64 | gcc (GCC) 14.3.1 20250617 (Red Hat 14.3.1-2) | clang version 21.1.8 (RESF 21.1.8-1.el10) | [always] madvise never | 1 | performance |

|  |  |
|---|---|
| sessions | 4 |
| timing processes | 16215 |
| answer measurements (final) | 14512 |
| measurements repeated because a neighbour core was busy | 75 |
| accepted although contended after 5 tries | 10 |
| metric | med over the samples of one process |
| gcc-O2-v3 repeated during the run: median / max deviation from its median | 0.16% / 4.06% (450 measurements) |

## Baselines: time of gcc-O2-v3 and speedup of the others over it

**small**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.28x |
| 3mm | 0.706 ms | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |
| atax | 20.3 us | scalar | 1.00x | 1.36x | 1.36x | 0.90x | 1.00x |
| axpy | 3.24 us | scalar | 1.02x | 2.06x | 2.06x | 2.06x | 1.00x |
| bicg | 52 us | scalar | 1.18x | 1.00x | 1.00x | 1.01x | 1.00x |
| dot | 7.44 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| gemm | 0.444 ms | scalar | 0.76x | 4.34x | 4.34x | 4.09x | 1.00x |
| gemver | 37.8 us | scalar | 0.99x | 1.42x | 1.40x | 0.93x | 0.38x |
| gesummv | 29.9 us | scalar | 0.95x | 1.00x | 1.00x | 1.00x | 0.96x |
| heat3d | 0.341 ms | scalar | 0.83x | 2.13x | 2.13x | 2.21x | 0.84x |
| histogram | 7.22 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| jacobi1d | 0.501 ms | scalar | 1.00x | 4.04x | 6.66x | 4.04x | 1.00x |
| jacobi2d | 0.266 ms | scalar | 1.00x | 2.63x | 2.62x | 2.43x | 0.98x |
| lower_bound | 0.365 ms | scalar | 1.00x | 1.01x | 1.01x | 1.03x | 0.98x |
| mvt | 23.6 us | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 1.00x |
| nrm2 | 14.9 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| popcount | 5.4 us | scalar | 0.02x | 1.11x | 1.11x | 3.23x | 0.02x |
| prefix_sum | 3.39 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.81x |
| scal | 5.53 us | scalar | 0.98x | 3.72x | 3.72x | 3.67x | 1.00x |
| sort8 | 0.103 ms | scalar | 1.00x | 1.00x | 1.00x | 5.27x | 1.04x |
| spmv | 6.54 us | scalar | 1.06x | 1.11x | 0.90x | 0.98x | 0.93x |
| syrk | 0.193 ms | scalar | 0.95x | 1.80x | 1.80x | 0.77x | 0.94x |
| trmm | 0.419 ms | scalar | 1.00x | 1.00x | 1.00x | 0.73x | 0.34x |
| trmv | 9.08 us | scalar | 1.00x | 0.99x | 0.99x | 0.64x | 0.28x |

**large**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 0.28x |
| 3mm | 1.12e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.29x |
| atax | 23.9 ms | scalar | 0.99x | 1.26x | 1.26x | 0.78x | 1.00x |
| axpy | 13 ms | scalar | 1.02x | 1.13x | 1.13x | 1.12x | 1.01x |
| bicg | 64.6 ms | scalar | 1.18x | 1.00x | 1.00x | 1.00x | 1.00x |
| dot | 16.6 ms | scalar | 0.99x | 0.99x | 1.48x | 0.60x | 0.99x |
| gemm | 482 ms | scalar | 0.76x | 3.33x | 3.33x | 3.39x | 1.00x |
| gemver | 61.6 ms | scalar | 0.99x | 1.14x | 1.13x | 0.89x | 0.48x |
| gesummv | 36.6 ms | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 1.00x |
| heat3d | 103 ms | scalar | 0.81x | 1.97x | 2.01x | 1.97x | 0.82x |
| histogram | 27.1 ms | scalar | 1.00x | 1.00x | 1.00x | 0.99x | 0.99x |
| jacobi1d | 108 ms | scalar | 0.99x | 2.38x | 2.38x | 2.37x | 0.99x |
| jacobi2d | 64.5 ms | scalar | 0.99x | 1.47x | 1.47x | 1.46x | 0.99x |
| lower_bound | 106 ms | scalar | 1.00x | 0.98x | 0.98x | 0.86x | 1.05x |
| mvt | 43.8 ms | scalar | 0.99x | 1.00x | 1.00x | 0.73x | 1.00x |
| nrm2 | 31.7 ms | scalar | 1.00x | 0.99x | 2.20x | 0.60x | 1.00x |
| popcount | 13.6 ms | scalar | 0.03x | 1.04x | 1.04x | 1.18x | 0.03x |
| prefix_sum | 12.4 ms | scalar | 1.00x | 0.99x | 0.99x | 0.99x | 0.99x |
| scal | 21.9 ms | scalar | 0.97x | 1.45x | 1.45x | 1.46x | 0.99x |
| sort8 | 222 ms | scalar | 1.00x | 1.00x | 1.00x | 1.92x | 1.04x |
| spmv | 49.6 ms | scalar | 1.00x | 0.99x | 0.88x | 1.08x | 1.00x |
| syrk | 503 ms | scalar | 0.99x | 1.08x | 1.08x | 0.95x | 0.99x |
| trmm | 1.13e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.79x | 0.36x |
| trmv | 8.71 ms | scalar | 1.00x | 1.01x | 1.01x | 0.63x | 0.31x |

## Passing cells that are wrong, crash or time out at the benchmark sizes

| model (run) | passing cells | not ok at benchmark sizes | share | wrong | crash | timeout |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | 249 | 1 | 0% | 0 | 0 | 1 |
| DeepSeek-V4-Flash (desc_thinking) | 264 | 4 | 2% | 0 | 1 | 3 |
| DeepSeek-V4-Flash (desc_viac) | 474 | 0 | 0% | 0 | 0 | 0 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 464 | 7 | 2% | 2 | 0 | 5 |
| GLM-5.3-Flash (desc_full) | 400 | 4 | 1% | 1 | 3 | 0 |
| GLM-5.3-Flash (desc_thinking) | 86 | 2 | 2% | 1 | 0 | 1 |
| GLM-5.3-Flash (desc_viac) | 478 | 1 | 0% | 1 | 0 | 0 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | 386 | 2 | 1% | 2 | 0 | 0 |
| Kimi-K3 (desc_full) | 475 | 0 | 0% | 0 | 0 | 0 |
| Kimi-K3 (desc_viac) | 480 | 0 | 0% | 0 | 0 | 0 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | 244 | 4 | 2% | 0 | 2 | 2 |
| Qwen3.8-27B@reasoning-none (desc_full) | 163 | 1 | 1% | 0 | 0 | 1 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | 148 | 0 | 0% | 0 | 0 | 0 |
| Qwen3.8-27B@reasoning-none (desc_viac) | 477 | 0 | 0% | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | 317 | 2 | 1% | 2 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | 439 | 7 | 2% | 1 | 0 | 6 |
| claude-haiku-5-5@thinking-on (desc_claude) | 479 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5-5@thinking-on (desc_claude) | 480 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_claude) | 477 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5@thinking-on (desc_claude) | 480 | 0 | 0% | 0 | 0 | 0 |
| claude-sonnet-5-5@thinking-on (desc_claude) | 476 | 0 | 0% | 0 | 0 | 0 |
| claude-sonnet-5@thinking-off (desc_claude) | 466 | 1 | 0% | 0 | 0 | 1 |
| claude-sonnet-5@thinking-on (desc_claude) | 480 | 0 | 0% | 0 | 0 | 0 |

<details><summary>cells</summary>

| model (run) | kernel | level | repeat | round | small | large |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | trmm | L3 | 3 | 2 | ok | timeout |
| DeepSeek-V4-Flash (desc_thinking) | axpy | L1 | 2 | 1 | crash | crash |
| DeepSeek-V4-Flash (desc_thinking) | gemm | L2 | 0 | 2 | ok | timeout |
| DeepSeek-V4-Flash (desc_thinking) | lower_bound | L2 | 3 | 0 | ok | timeout |
| DeepSeek-V4-Flash (desc_thinking) | trmm | L3 | 4 | 2 | ok | timeout |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 2mm | L1 | 3 | 2 | ok | timeout |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 2mm | L3 | 3 | 1 | ok | timeout |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | axpy | L3 | 3 | 0 | wrong_large | wrong_large |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | dot | L1 | 4 | 0 | wrong_large | wrong_large |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | gemm | L2 | 2 | 0 | ok | timeout |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | trmm | L2 | 4 | 0 | ok | timeout |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | trmm | L3 | 2 | 0 | ok | timeout |
| GLM-5.3-Flash (desc_full) | 2mm | L0 | 1 | 3 | ok | wrong_large |
| GLM-5.3-Flash (desc_full) | gemm | L0 | 3 | 1 | ok | crash |
| GLM-5.3-Flash (desc_full) | gemm | L3 | 2 | 1 | crash | crash |
| GLM-5.3-Flash (desc_full) | prefix_sum | L0 | 3 | 0 | crash | crash |
| GLM-5.3-Flash (desc_thinking) | popcount | L0 | 0 | 2 | wrong_large | wrong_large |
| GLM-5.3-Flash (desc_thinking) | trmm | L0 | 0 | 1 | ok | timeout |
| GLM-5.3-Flash (desc_viac) | syrk | L3 | 0 | 0 | wrong_large | wrong_large |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | gemm | L1 | 1 | 0 | wrong_large | wrong_large |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | nrm2 | L1 | 4 | 0 | wrong_large | ok |
| Qwen3.8-27B@reasoning-low (desc_thinking) | lower_bound | L1 | 0 | 1 | ok | timeout |
| Qwen3.8-27B@reasoning-low (desc_thinking) | scal | L2 | 2 | 1 | crash | crash |
| Qwen3.8-27B@reasoning-low (desc_thinking) | scal | L3 | 4 | 2 | crash | crash |
| Qwen3.8-27B@reasoning-low (desc_thinking) | trmm | L2 | 1 | 3 | ok | timeout |
| Qwen3.8-27B@reasoning-none (desc_full) | trmm | L1 | 1 | 3 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | axpy | L3 | 1 | 0 | wrong_large | wrong_large |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | dot | L3 | 0 | 1 | wrong_large | wrong_large |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | gemm | L0 | 2 | 2 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | gemm | L2 | 1 | 2 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | gemm | L2 | 2 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | nrm2 | L1 | 4 | 0 | wrong_large | wrong_large |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | trmm | L1 | 0 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | trmm | L1 | 1 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | trmm | L3 | 1 | 1 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_claude) | trmm | L0 | 0 | 0 | ok | timeout |

</details>

## Speedup over gcc-O2-v3 per model

| model (run) | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 249 | 1.10x [0.86, 1.45] | 54% | 90% | 3% |
| DeepSeek-V4-Flash (desc_full) | large | 249 | 1.05x [0.89, 1.28] | 58% | 92% | 2% |
| DeepSeek-V4-Flash (desc_thinking) | small | 264 | 1.03x [0.81, 1.35] | 50% | 88% | 3% |
| DeepSeek-V4-Flash (desc_thinking) | large | 264 | 0.99x [0.84, 1.14] | 55% | 91% | 3% |
| DeepSeek-V4-Flash (desc_viac) | small | 474 | 1.10x [1.00, 1.26] | 85% | 100% | 0% |
| DeepSeek-V4-Flash (desc_viac) | large | 474 | 1.05x [0.97, 1.17] | 91% | 100% | 0% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 464 | 1.65x [1.20, 2.26] | 67% | 90% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 464 | 1.68x [1.28, 2.21] | 76% | 94% | 2% |
| GLM-5.3-Flash (desc_full) | small | 400 | 2.69x [2.00, 3.63] | 87% | 97% | 0% |
| GLM-5.3-Flash (desc_full) | large | 400 | 2.07x [1.59, 2.74] | 88% | 98% | 0% |
| GLM-5.3-Flash (desc_thinking) | small | 86 | 2.28x [1.68, 3.10] | 84% | 94% | 1% |
| GLM-5.3-Flash (desc_thinking) | large | 86 | 2.08x [1.61, 2.73] | 86% | 98% | 1% |
| GLM-5.3-Flash (desc_viac) | small | 478 | 1.29x [1.11, 1.56] | 87% | 97% | 0% |
| GLM-5.3-Flash (desc_viac) | large | 478 | 1.27x [1.07, 1.54] | 90% | 97% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | small | 386 | 3.66x [2.71, 4.96] | 89% | 99% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | large | 386 | 2.40x [1.79, 3.23] | 92% | 100% | 0% |
| Kimi-K3 (desc_full) | small | 475 | 3.46x [2.56, 4.74] | 90% | 99% | 0% |
| Kimi-K3 (desc_full) | large | 475 | 2.35x [1.77, 3.15] | 93% | 99% | 0% |
| Kimi-K3 (desc_viac) | small | 480 | 1.32x [1.11, 1.62] | 86% | 99% | 0% |
| Kimi-K3 (desc_viac) | large | 480 | 1.31x [1.10, 1.60] | 90% | 99% | 0% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | small | 244 | 1.33x [0.98, 1.80] | 65% | 91% | 2% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | large | 244 | 1.48x [1.15, 1.97] | 77% | 94% | 1% |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 163 | 1.00x [0.79, 1.32] | 46% | 94% | 3% |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 163 | 1.02x [0.86, 1.26] | 50% | 94% | 1% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | small | 148 | 0.99x [0.76, 1.31] | 48% | 93% | 3% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | large | 148 | 0.99x [0.81, 1.25] | 58% | 92% | 1% |
| Qwen3.8-27B@reasoning-none (desc_viac) | small | 477 | 1.00x [0.82, 1.20] | 81% | 97% | 2% |
| Qwen3.8-27B@reasoning-none (desc_viac) | large | 477 | 0.96x [0.80, 1.13] | 87% | 98% | 2% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | 317 | 1.02x [0.78, 1.38] | 46% | 89% | 2% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | 317 | 0.92x [0.75, 1.11] | 50% | 90% | 2% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 439 | 0.99x [0.76, 1.30] | 44% | 92% | 3% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 439 | 0.97x [0.81, 1.18] | 56% | 93% | 3% |
| claude-haiku-5-5@thinking-on (desc_claude) | small | 479 | 2.20x [1.70, 2.90] | 88% | 99% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | large | 479 | 1.73x [1.38, 2.27] | 91% | 99% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | small | 480 | 4.00x [2.95, 5.46] | 94% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | large | 480 | 2.47x [1.86, 3.32] | 98% | 100% | 0% |
| claude-opus-5@thinking-off (desc_claude) | small | 477 | 4.25x [3.05, 5.92] | 91% | 98% | 0% |
| claude-opus-5@thinking-off (desc_claude) | large | 477 | 2.54x [1.86, 3.50] | 92% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | small | 480 | 4.95x [3.54, 7.00] | 94% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | large | 480 | 2.85x [2.03, 4.05] | 96% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | 476 | 2.30x [1.71, 3.14] | 85% | 97% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | 476 | 1.73x [1.38, 2.20] | 86% | 97% | 0% |
| claude-sonnet-5@thinking-off (desc_claude) | small | 466 | 1.96x [1.46, 2.68] | 73% | 97% | 1% |
| claude-sonnet-5@thinking-off (desc_claude) | large | 466 | 1.83x [1.46, 2.37] | 86% | 98% | 1% |
| claude-sonnet-5@thinking-on (desc_claude) | small | 480 | 1.91x [1.41, 2.61] | 69% | 96% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | large | 480 | 1.73x [1.32, 2.34] | 80% | 98% | 0% |

## Speedup per model and level

| model (run) | level | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | L0 | small | 72 | 1.00x [0.64, 1.50] | 53% | 89% | 4% |
| DeepSeek-V4-Flash (desc_full) | L0 | large | 72 | 0.95x [0.64, 1.31] | 60% | 90% | 4% |
| DeepSeek-V4-Flash (desc_full) | L1 | small | 62 | 1.23x [0.96, 1.61] | 66% | 94% | 2% |
| DeepSeek-V4-Flash (desc_full) | L1 | large | 62 | 1.21x [1.00, 1.53] | 71% | 98% | 2% |
| DeepSeek-V4-Flash (desc_full) | L2 | small | 52 | 1.13x [0.81, 1.61] | 50% | 87% | 4% |
| DeepSeek-V4-Flash (desc_full) | L2 | large | 52 | 1.08x [0.84, 1.42] | 44% | 87% | 2% |
| DeepSeek-V4-Flash (desc_full) | L3 | small | 63 | 1.13x [0.84, 1.54] | 48% | 92% | 2% |
| DeepSeek-V4-Flash (desc_full) | L3 | large | 63 | 1.08x [0.91, 1.29] | 56% | 94% | 2% |
| DeepSeek-V4-Flash (desc_thinking) | L0 | small | 70 | 0.93x [0.64, 1.34] | 49% | 81% | 6% |
| DeepSeek-V4-Flash (desc_thinking) | L0 | large | 70 | 0.87x [0.64, 1.12] | 56% | 89% | 6% |
| DeepSeek-V4-Flash (desc_thinking) | L1 | small | 65 | 1.06x [0.74, 1.52] | 49% | 88% | 3% |
| DeepSeek-V4-Flash (desc_thinking) | L1 | large | 65 | 1.04x [0.77, 1.40] | 52% | 92% | 3% |
| DeepSeek-V4-Flash (desc_thinking) | L2 | small | 63 | 1.00x [0.75, 1.35] | 44% | 90% | 3% |
| DeepSeek-V4-Flash (desc_thinking) | L2 | large | 63 | 0.99x [0.86, 1.13] | 46% | 90% | 3% |
| DeepSeek-V4-Flash (desc_thinking) | L3 | small | 66 | 1.15x [0.86, 1.56] | 59% | 91% | 2% |
| DeepSeek-V4-Flash (desc_thinking) | L3 | large | 66 | 1.10x [0.92, 1.31] | 64% | 92% | 2% |
| DeepSeek-V4-Flash (desc_viac) | L0 | small | 120 | 1.08x [1.02, 1.20] | 92% | 100% | 0% |
| DeepSeek-V4-Flash (desc_viac) | L0 | large | 120 | 1.06x [1.01, 1.15] | 98% | 100% | 0% |
| DeepSeek-V4-Flash (desc_viac) | L1 | small | 118 | 1.17x [1.04, 1.35] | 90% | 100% | 0% |
| DeepSeek-V4-Flash (desc_viac) | L1 | large | 118 | 1.13x [1.02, 1.29] | 95% | 100% | 0% |
| DeepSeek-V4-Flash (desc_viac) | L2 | small | 118 | 1.10x [0.96, 1.30] | 79% | 99% | 1% |
| DeepSeek-V4-Flash (desc_viac) | L2 | large | 118 | 1.00x [0.89, 1.14] | 84% | 99% | 1% |
| DeepSeek-V4-Flash (desc_viac) | L3 | small | 118 | 1.08x [0.95, 1.25] | 80% | 99% | 1% |
| DeepSeek-V4-Flash (desc_viac) | L3 | large | 118 | 1.00x [0.89, 1.13] | 85% | 99% | 1% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L0 | small | 117 | 1.60x [1.09, 2.35] | 63% | 90% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L0 | large | 117 | 1.55x [1.15, 2.12] | 77% | 94% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L1 | small | 116 | 1.69x [1.22, 2.35] | 68% | 90% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L1 | large | 116 | 1.81x [1.38, 2.39] | 78% | 94% | 1% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L2 | small | 116 | 1.68x [1.22, 2.28] | 71% | 91% | 3% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L2 | large | 116 | 1.66x [1.27, 2.19] | 77% | 92% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L3 | small | 115 | 1.57x [1.16, 2.17] | 66% | 90% | 2% |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | L3 | large | 115 | 1.70x [1.31, 2.23] | 74% | 96% | 2% |
| GLM-5.3-Flash (desc_full) | L0 | small | 99 | 2.50x [1.71, 3.56] | 88% | 97% | 1% |
| GLM-5.3-Flash (desc_full) | L0 | large | 99 | 1.95x [1.39, 2.72] | 84% | 96% | 1% |
| GLM-5.3-Flash (desc_full) | L1 | small | 102 | 2.83x [2.15, 3.69] | 91% | 99% | 0% |
| GLM-5.3-Flash (desc_full) | L1 | large | 102 | 2.14x [1.67, 2.76] | 90% | 100% | 0% |
| GLM-5.3-Flash (desc_full) | L2 | small | 96 | 2.67x [1.95, 3.66] | 83% | 97% | 0% |
| GLM-5.3-Flash (desc_full) | L2 | large | 96 | 2.10x [1.61, 2.80] | 91% | 100% | 0% |
| GLM-5.3-Flash (desc_full) | L3 | small | 103 | 2.72x [2.05, 3.70] | 85% | 96% | 0% |
| GLM-5.3-Flash (desc_full) | L3 | large | 103 | 2.10x [1.62, 2.79] | 86% | 98% | 0% |
| GLM-5.3-Flash (desc_thinking) | L0 | small | 43 | 1.88x [1.13, 2.97] | 81% | 88% | 2% |
| GLM-5.3-Flash (desc_thinking) | L0 | large | 43 | 1.90x [1.50, 2.47] | 84% | 95% | 2% |
| GLM-5.3-Flash (desc_thinking) | L1 | small | 0 | - | - | - | - |
| GLM-5.3-Flash (desc_thinking) | L1 | large | 0 | - | - | - | - |
| GLM-5.3-Flash (desc_thinking) | L2 | small | 0 | - | - | - | - |
| GLM-5.3-Flash (desc_thinking) | L2 | large | 0 | - | - | - | - |
| GLM-5.3-Flash (desc_thinking) | L3 | small | 43 | 2.38x [1.81, 3.05] | 86% | 100% | 0% |
| GLM-5.3-Flash (desc_thinking) | L3 | large | 43 | 2.03x [1.60, 2.64] | 88% | 100% | 0% |
| GLM-5.3-Flash (desc_viac) | L0 | small | 120 | 1.29x [1.12, 1.54] | 91% | 98% | 0% |
| GLM-5.3-Flash (desc_viac) | L0 | large | 120 | 1.26x [1.06, 1.54] | 92% | 98% | 0% |
| GLM-5.3-Flash (desc_viac) | L1 | small | 120 | 1.32x [1.12, 1.62] | 90% | 98% | 0% |
| GLM-5.3-Flash (desc_viac) | L1 | large | 120 | 1.32x [1.11, 1.60] | 95% | 98% | 0% |
| GLM-5.3-Flash (desc_viac) | L2 | small | 118 | 1.27x [1.08, 1.58] | 84% | 97% | 0% |
| GLM-5.3-Flash (desc_viac) | L2 | large | 118 | 1.24x [1.05, 1.50] | 86% | 97% | 0% |
| GLM-5.3-Flash (desc_viac) | L3 | small | 120 | 1.27x [1.07, 1.58] | 82% | 96% | 0% |
| GLM-5.3-Flash (desc_viac) | L3 | large | 120 | 1.24x [1.03, 1.51] | 85% | 96% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L0 | small | 91 | 3.34x [2.51, 4.45] | 91% | 100% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L0 | large | 91 | 2.31x [1.73, 3.10] | 92% | 100% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L1 | small | 101 | 3.81x [2.78, 5.30] | 89% | 97% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L1 | large | 101 | 2.41x [1.79, 3.25] | 91% | 99% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L2 | small | 97 | 3.82x [2.75, 5.34] | 89% | 99% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L2 | large | 97 | 2.47x [1.81, 3.37] | 93% | 100% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L3 | small | 97 | 3.67x [2.70, 5.01] | 89% | 99% | 0% |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | L3 | large | 97 | 2.39x [1.77, 3.24] | 94% | 100% | 0% |
| Kimi-K3 (desc_full) | L0 | small | 120 | 3.18x [2.31, 4.41] | 88% | 98% | 0% |
| Kimi-K3 (desc_full) | L0 | large | 120 | 2.25x [1.70, 3.03] | 92% | 99% | 0% |
| Kimi-K3 (desc_full) | L1 | small | 120 | 3.55x [2.64, 4.82] | 89% | 100% | 0% |
| Kimi-K3 (desc_full) | L1 | large | 120 | 2.44x [1.86, 3.26] | 96% | 100% | 0% |
| Kimi-K3 (desc_full) | L2 | small | 117 | 3.68x [2.70, 5.05] | 92% | 99% | 0% |
| Kimi-K3 (desc_full) | L2 | large | 117 | 2.37x [1.76, 3.19] | 93% | 99% | 0% |
| Kimi-K3 (desc_full) | L3 | small | 118 | 3.44x [2.55, 4.73] | 92% | 98% | 0% |
| Kimi-K3 (desc_full) | L3 | large | 118 | 2.35x [1.76, 3.19] | 91% | 99% | 0% |
| Kimi-K3 (desc_viac) | L0 | small | 120 | 1.28x [1.12, 1.51] | 91% | 99% | 0% |
| Kimi-K3 (desc_viac) | L0 | large | 120 | 1.27x [1.10, 1.51] | 98% | 99% | 0% |
| Kimi-K3 (desc_viac) | L1 | small | 120 | 1.37x [1.14, 1.74] | 89% | 99% | 0% |
| Kimi-K3 (desc_viac) | L1 | large | 120 | 1.39x [1.15, 1.74] | 97% | 99% | 0% |
| Kimi-K3 (desc_viac) | L2 | small | 120 | 1.37x [1.12, 1.77] | 81% | 98% | 0% |
| Kimi-K3 (desc_viac) | L2 | large | 120 | 1.34x [1.08, 1.71] | 83% | 98% | 0% |
| Kimi-K3 (desc_viac) | L3 | small | 120 | 1.25x [1.03, 1.57] | 82% | 98% | 0% |
| Kimi-K3 (desc_viac) | L3 | large | 120 | 1.24x [1.02, 1.53] | 83% | 98% | 0% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L0 | small | 65 | 1.67x [1.15, 2.47] | 72% | 95% | 2% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L0 | large | 65 | 1.77x [1.36, 2.40] | 85% | 97% | 0% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L1 | small | 52 | 1.25x [0.83, 1.89] | 56% | 88% | 2% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L1 | large | 52 | 1.53x [1.19, 2.03] | 77% | 94% | 2% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L2 | small | 65 | 1.19x [0.81, 1.76] | 62% | 85% | 3% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L2 | large | 65 | 1.31x [0.89, 1.89] | 75% | 89% | 3% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L3 | small | 62 | 1.64x [1.22, 2.20] | 69% | 94% | 0% |
| Qwen3.8-27B@reasoning-low (desc_thinking) | L3 | large | 62 | 1.54x [1.20, 2.00] | 71% | 95% | 0% |
| Qwen3.8-27B@reasoning-none (desc_full) | L0 | small | 51 | 0.89x [0.68, 1.20] | 39% | 92% | 2% |
| Qwen3.8-27B@reasoning-none (desc_full) | L0 | large | 51 | 0.91x [0.74, 1.11] | 37% | 94% | 2% |
| Qwen3.8-27B@reasoning-none (desc_full) | L1 | small | 39 | 0.94x [0.59, 1.49] | 54% | 95% | 5% |
| Qwen3.8-27B@reasoning-none (desc_full) | L1 | large | 39 | 1.07x [0.77, 1.47] | 62% | 95% | 3% |
| Qwen3.8-27B@reasoning-none (desc_full) | L2 | small | 36 | 0.95x [0.78, 1.18] | 44% | 97% | 3% |
| Qwen3.8-27B@reasoning-none (desc_full) | L2 | large | 36 | 0.91x [0.78, 1.04] | 44% | 94% | 0% |
| Qwen3.8-27B@reasoning-none (desc_full) | L3 | small | 37 | 1.08x [0.82, 1.50] | 49% | 95% | 3% |
| Qwen3.8-27B@reasoning-none (desc_full) | L3 | large | 37 | 1.02x [0.80, 1.37] | 62% | 92% | 0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L0 | small | 37 | 0.92x [0.67, 1.31] | 51% | 86% | 5% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L0 | large | 37 | 0.93x [0.71, 1.22] | 59% | 86% | 3% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L1 | small | 42 | 0.89x [0.50, 1.45] | 40% | 95% | 5% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L1 | large | 42 | 1.00x [0.70, 1.43] | 52% | 95% | 0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L2 | small | 34 | 1.35x [1.01, 1.87] | 59% | 97% | 0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L2 | large | 34 | 1.27x [1.01, 1.68] | 65% | 94% | 0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L3 | small | 35 | 1.03x [0.81, 1.38] | 43% | 91% | 0% |
| Qwen3.8-27B@reasoning-none (desc_thinking) | L3 | large | 35 | 1.02x [0.83, 1.30] | 57% | 91% | 0% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L0 | small | 120 | 1.02x [0.95, 1.10] | 92% | 98% | 0% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L0 | large | 120 | 1.03x [0.99, 1.09] | 98% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L1 | small | 120 | 1.05x [0.87, 1.27] | 84% | 98% | 2% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L1 | large | 120 | 1.04x [0.87, 1.23] | 89% | 98% | 2% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L2 | small | 119 | 0.93x [0.65, 1.22] | 73% | 96% | 4% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L2 | large | 119 | 0.87x [0.63, 1.10] | 79% | 96% | 4% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L3 | small | 118 | 1.00x [0.78, 1.23] | 73% | 97% | 3% |
| Qwen3.8-27B@reasoning-none (desc_viac) | L3 | large | 118 | 0.93x [0.75, 1.12] | 81% | 97% | 3% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L0 | small | 84 | 0.88x [0.57, 1.31] | 42% | 82% | 6% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L0 | large | 84 | 0.81x [0.57, 1.09] | 49% | 87% | 6% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L1 | small | 80 | 1.14x [0.88, 1.53] | 45% | 94% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L1 | large | 80 | 1.04x [0.86, 1.26] | 52% | 94% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L2 | small | 75 | 1.07x [0.83, 1.42] | 45% | 95% | 1% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L2 | large | 75 | 0.93x [0.76, 1.12] | 45% | 91% | 1% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L3 | small | 78 | 1.09x [0.83, 1.47] | 51% | 87% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | L3 | large | 78 | 0.99x [0.84, 1.19] | 51% | 90% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L0 | small | 112 | 0.85x [0.56, 1.22] | 45% | 87% | 5% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L0 | large | 112 | 0.84x [0.59, 1.11] | 59% | 90% | 5% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L1 | small | 111 | 1.07x [0.82, 1.41] | 43% | 94% | 2% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L1 | large | 111 | 1.08x [0.94, 1.27] | 55% | 96% | 2% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L2 | small | 112 | 1.03x [0.76, 1.38] | 44% | 92% | 3% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L2 | large | 112 | 1.00x [0.82, 1.22] | 57% | 89% | 3% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L3 | small | 104 | 1.11x [0.87, 1.44] | 42% | 98% | 1% |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | L3 | large | 104 | 1.04x [0.89, 1.24] | 51% | 95% | 1% |
| claude-haiku-5-5@thinking-on (desc_claude) | L0 | small | 120 | 1.84x [1.46, 2.43] | 89% | 98% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L0 | large | 120 | 1.61x [1.28, 2.12] | 90% | 98% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L1 | small | 120 | 2.02x [1.50, 2.75] | 87% | 99% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L1 | large | 120 | 1.64x [1.30, 2.17] | 86% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L2 | small | 119 | 2.60x [1.92, 3.57] | 89% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L2 | large | 119 | 1.87x [1.47, 2.49] | 97% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L3 | small | 120 | 2.42x [1.83, 3.19] | 87% | 99% | 0% |
| claude-haiku-5-5@thinking-on (desc_claude) | L3 | large | 120 | 1.81x [1.45, 2.35] | 92% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L0 | small | 120 | 3.72x [2.66, 5.21] | 89% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L0 | large | 120 | 2.31x [1.74, 3.13] | 96% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L1 | small | 120 | 4.02x [2.96, 5.52] | 95% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L1 | large | 120 | 2.48x [1.85, 3.36] | 97% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L2 | small | 120 | 4.14x [3.10, 5.60] | 96% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L2 | large | 120 | 2.54x [1.91, 3.40] | 100% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L3 | small | 120 | 4.15x [3.08, 5.68] | 96% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_claude) | L3 | large | 120 | 2.55x [1.91, 3.45] | 98% | 100% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L0 | small | 120 | 4.14x [2.98, 5.72] | 92% | 98% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L0 | large | 120 | 2.47x [1.83, 3.37] | 92% | 100% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L1 | small | 119 | 4.27x [3.00, 6.04] | 90% | 97% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L1 | large | 119 | 2.61x [1.88, 3.65] | 92% | 100% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L2 | small | 119 | 4.36x [3.08, 6.12] | 91% | 99% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L2 | large | 119 | 2.59x [1.86, 3.65] | 92% | 100% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L3 | small | 119 | 4.23x [3.06, 5.85] | 92% | 98% | 0% |
| claude-opus-5@thinking-off (desc_claude) | L3 | large | 119 | 2.51x [1.84, 3.43] | 92% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L0 | small | 120 | 4.79x [3.41, 6.82] | 95% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L0 | large | 120 | 2.79x [2.00, 3.99] | 97% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L1 | small | 120 | 4.98x [3.54, 7.08] | 93% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L1 | large | 120 | 2.86x [2.04, 4.12] | 96% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L2 | small | 120 | 5.04x [3.53, 7.22] | 92% | 99% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L2 | large | 120 | 2.90x [2.06, 4.10] | 96% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L3 | small | 120 | 4.99x [3.54, 7.07] | 94% | 100% | 0% |
| claude-opus-5@thinking-on (desc_claude) | L3 | large | 120 | 2.85x [2.04, 4.02] | 96% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L0 | small | 120 | 2.24x [1.63, 3.15] | 85% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L0 | large | 120 | 1.75x [1.34, 2.39] | 86% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L1 | small | 120 | 2.64x [1.92, 3.80] | 88% | 98% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L1 | large | 120 | 1.86x [1.46, 2.45] | 90% | 98% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L2 | small | 117 | 2.31x [1.68, 3.29] | 88% | 97% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L2 | large | 117 | 1.75x [1.38, 2.26] | 85% | 97% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L3 | small | 119 | 2.03x [1.52, 2.76] | 80% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_claude) | L3 | large | 119 | 1.57x [1.28, 1.96] | 84% | 96% | 0% |
| claude-sonnet-5@thinking-off (desc_claude) | L0 | small | 116 | 1.57x [1.11, 2.22] | 66% | 96% | 3% |
| claude-sonnet-5@thinking-off (desc_claude) | L0 | large | 116 | 1.50x [1.12, 1.97] | 82% | 97% | 3% |
| claude-sonnet-5@thinking-off (desc_claude) | L1 | small | 118 | 2.24x [1.67, 3.05] | 75% | 99% | 0% |
| claude-sonnet-5@thinking-off (desc_claude) | L1 | large | 118 | 1.92x [1.52, 2.50] | 89% | 100% | 0% |
| claude-sonnet-5@thinking-off (desc_claude) | L2 | small | 115 | 2.01x [1.43, 2.79] | 76% | 96% | 2% |
| claude-sonnet-5@thinking-off (desc_claude) | L2 | large | 115 | 1.98x [1.52, 2.68] | 90% | 98% | 0% |
| claude-sonnet-5@thinking-off (desc_claude) | L3 | small | 117 | 2.06x [1.49, 2.90] | 73% | 97% | 1% |
| claude-sonnet-5@thinking-off (desc_claude) | L3 | large | 117 | 1.93x [1.49, 2.57] | 85% | 99% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L0 | small | 120 | 1.74x [1.28, 2.40] | 70% | 95% | 1% |
| claude-sonnet-5@thinking-on (desc_claude) | L0 | large | 120 | 1.64x [1.24, 2.24] | 78% | 97% | 1% |
| claude-sonnet-5@thinking-on (desc_claude) | L1 | small | 120 | 1.89x [1.40, 2.61] | 68% | 96% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L1 | large | 120 | 1.70x [1.29, 2.29] | 79% | 97% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L2 | small | 120 | 1.91x [1.38, 2.66] | 65% | 96% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L2 | large | 120 | 1.76x [1.34, 2.36] | 79% | 99% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L3 | small | 120 | 2.11x [1.53, 2.95] | 72% | 98% | 0% |
| claude-sonnet-5@thinking-on (desc_claude) | L3 | large | 120 | 1.81x [1.37, 2.46] | 82% | 98% | 0% |

## Speedup per kernel category (all models)

| category | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| blas1 | small | 1246 | 3.10x [2.30, 4.04] | 97% | 99% | 0% |
| blas1 | large | 1246 | 1.41x [1.19, 1.72] | 95% | 99% | 0% |
| blas2 | small | 1707 | 3.45x [2.30, 5.23] | 82% | 99% | 0% |
| blas2 | large | 1707 | 2.49x [1.73, 3.69] | 89% | 99% | 0% |
| blas3 | small | 1345 | 2.01x [1.66, 2.43] | 68% | 93% | 1% |
| blas3 | large | 1345 | 2.46x [2.00, 3.14] | 78% | 95% | 1% |
| integer | small | 965 | 0.93x [0.82, 1.15] | 54% | 88% | 3% |
| integer | large | 965 | 0.90x [0.77, 1.02] | 77% | 92% | 2% |
| irregular | small | 867 | 1.88x [0.66, 6.84] | 65% | 98% | 1% |
| irregular | large | 867 | 1.75x [0.87, 6.12] | 52% | 99% | 0% |
| stencil | small | 843 | 1.88x [1.33, 3.24] | 76% | 94% | 0% |
| stencil | large | 843 | 1.42x [1.15, 2.02] | 80% | 96% | 0% |

## LLM asm vs other code: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster. Kernels where both sides have timed code.

| asm model (run) | size | vs same model's C (gcc O2 v3) | vs hand.S | vs gcc O3 native | vs gcc O3 native fast-math | vs clang O3 native |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 1.00x [0.80, 1.28] | 1.69x [1.26, 2.39] | 0.79x [0.59, 1.08] | 0.69x [0.54, 0.91] | 0.87x [0.63, 1.23] |
| DeepSeek-V4-Flash (desc_full) | large | 1.00x [0.88, 1.15] | 1.53x [1.19, 2.07] | 0.88x [0.71, 1.13] | 0.84x [0.68, 1.07] | 1.01x [0.79, 1.30] |
| DeepSeek-V4-Flash (desc_thinking) | small | 0.93x [0.73, 1.21] | 1.58x [1.14, 2.24] | 0.74x [0.54, 1.01] | 0.65x [0.49, 0.85] | 0.81x [0.58, 1.14] |
| DeepSeek-V4-Flash (desc_thinking) | large | 0.94x [0.82, 1.08] | 1.45x [1.10, 1.99] | 0.83x [0.67, 1.02] | 0.80x [0.64, 0.97] | 0.95x [0.73, 1.19] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | - | 2.52x [1.70, 3.82] | 1.18x [0.83, 1.72] | 1.04x [0.74, 1.47] | 1.29x [0.88, 1.91] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | - | 2.46x [1.70, 3.60] | 1.42x [1.06, 1.92] | 1.35x [1.00, 1.86] | 1.61x [1.15, 2.23] |
| GLM-5.3-Flash (desc_full) | small | 2.08x [1.68, 2.54] | 4.11x [2.68, 6.53] | 1.92x [1.36, 2.79] | 1.69x [1.18, 2.52] | 2.11x [1.45, 3.12] |
| GLM-5.3-Flash (desc_full) | large | 1.63x [1.40, 1.91] | 3.04x [2.02, 4.67] | 1.75x [1.31, 2.44] | 1.67x [1.24, 2.35] | 1.99x [1.46, 2.80] |
| GLM-5.3-Flash (desc_thinking) | small | 1.77x [1.30, 2.34] | 3.49x [2.29, 5.62] | 1.63x [1.16, 2.31] | 1.44x [1.01, 2.08] | 1.80x [1.24, 2.61] |
| GLM-5.3-Flash (desc_thinking) | large | 1.64x [1.39, 1.91] | 3.04x [2.04, 4.73] | 1.75x [1.34, 2.40] | 1.68x [1.25, 2.32] | 1.99x [1.47, 2.75] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | small | - | 5.61x [3.67, 8.77] | 2.62x [1.79, 3.89] | 2.31x [1.57, 3.47] | 2.88x [1.87, 4.42] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | large | - | 3.52x [2.28, 5.53] | 2.03x [1.48, 2.88] | 1.94x [1.40, 2.79] | 2.31x [1.65, 3.33] |
| Kimi-K3 (desc_full) | small | 2.63x [2.12, 3.27] | 5.29x [3.48, 8.22] | 2.47x [1.71, 3.67] | 2.18x [1.50, 3.27] | 2.72x [1.80, 4.16] |
| Kimi-K3 (desc_full) | large | 1.80x [1.54, 2.09] | 3.45x [2.30, 5.24] | 1.99x [1.47, 2.80] | 1.90x [1.39, 2.69] | 2.26x [1.63, 3.19] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | small | - | 2.03x [1.43, 2.98] | 0.95x [0.69, 1.34] | 0.83x [0.63, 1.12] | 1.04x [0.76, 1.45] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | large | - | 2.16x [1.54, 3.13] | 1.25x [0.92, 1.71] | 1.19x [0.89, 1.63] | 1.42x [1.06, 1.92] |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 1.01x [0.81, 1.30] | 1.48x [1.05, 2.19] | 0.71x [0.50, 1.03] | 0.62x [0.44, 0.92] | 0.77x [0.54, 1.09] |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 1.06x [0.91, 1.27] | 1.44x [1.05, 2.07] | 0.86x [0.66, 1.13] | 0.82x [0.62, 1.08] | 0.96x [0.72, 1.26] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | small | 1.00x [0.80, 1.28] | 1.40x [0.97, 2.17] | 0.69x [0.48, 1.01] | 0.60x [0.42, 0.89] | 0.73x [0.51, 1.08] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | large | 1.03x [0.86, 1.25] | 1.34x [0.97, 1.99] | 0.82x [0.61, 1.11] | 0.78x [0.59, 1.06] | 0.91x [0.66, 1.22] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | - | 1.56x [1.12, 2.23] | 0.73x [0.51, 1.05] | 0.64x [0.45, 0.90] | 0.80x [0.54, 1.18] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | - | 1.35x [1.02, 1.83] | 0.78x [0.58, 1.01] | 0.74x [0.56, 0.97] | 0.88x [0.64, 1.17] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | - | 1.51x [1.13, 2.07] | 0.71x [0.50, 1.00] | 0.62x [0.45, 0.85] | 0.78x [0.51, 1.14] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | - | 1.43x [1.13, 1.87] | 0.82x [0.64, 1.05] | 0.79x [0.61, 1.00] | 0.94x [0.70, 1.23] |
| claude-haiku-5-5@thinking-on (desc_claude) | small | - | 3.37x [2.36, 5.11] | 1.57x [1.14, 2.19] | 1.39x [0.98, 2.00] | 1.73x [1.25, 2.42] |
| claude-haiku-5-5@thinking-on (desc_claude) | large | - | 2.53x [1.79, 3.69] | 1.46x [1.11, 1.97] | 1.39x [1.05, 1.92] | 1.66x [1.26, 2.21] |
| claude-opus-5-5@thinking-on (desc_claude) | small | - | 6.12x [3.98, 9.71] | 2.86x [1.95, 4.28] | 2.52x [1.74, 3.75] | 3.15x [2.05, 4.89] |
| claude-opus-5-5@thinking-on (desc_claude) | large | - | 3.62x [2.38, 5.63] | 2.08x [1.53, 2.93] | 1.99x [1.45, 2.84] | 2.37x [1.69, 3.38] |
| claude-opus-5@thinking-off (desc_claude) | small | - | 6.50x [4.12, 10.41] | 3.03x [2.02, 4.59] | 2.67x [1.80, 4.07] | 3.34x [2.11, 5.31] |
| claude-opus-5@thinking-off (desc_claude) | large | - | 3.73x [2.38, 5.88] | 2.15x [1.53, 3.09] | 2.05x [1.45, 2.99] | 2.44x [1.71, 3.55] |
| claude-opus-5@thinking-on (desc_claude) | small | - | 7.57x [4.71, 12.33] | 3.54x [2.28, 5.46] | 3.11x [2.04, 4.94] | 3.89x [2.45, 6.15] |
| claude-opus-5@thinking-on (desc_claude) | large | - | 4.18x [2.63, 6.77] | 2.41x [1.69, 3.56] | 2.30x [1.59, 3.44] | 2.74x [1.88, 4.05] |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | - | 3.52x [2.55, 4.97] | 1.64x [1.17, 2.39] | 1.45x [1.07, 2.07] | 1.81x [1.20, 2.75] |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | - | 2.54x [1.85, 3.58] | 1.46x [1.15, 1.92] | 1.40x [1.09, 1.84] | 1.66x [1.27, 2.23] |
| claude-sonnet-5@thinking-off (desc_claude) | small | - | 3.01x [2.06, 4.59] | 1.40x [1.01, 2.02] | 1.24x [0.92, 1.71] | 1.55x [1.10, 2.19] |
| claude-sonnet-5@thinking-off (desc_claude) | large | - | 2.68x [1.88, 3.92] | 1.54x [1.20, 2.05] | 1.48x [1.14, 1.98] | 1.76x [1.34, 2.34] |
| claude-sonnet-5@thinking-on (desc_claude) | small | - | 2.92x [2.01, 4.35] | 1.36x [0.97, 1.94] | 1.20x [0.87, 1.71] | 1.50x [1.05, 2.16] |
| claude-sonnet-5@thinking-on (desc_claude) | large | - | 2.53x [1.80, 3.67] | 1.46x [1.09, 2.01] | 1.39x [1.03, 1.96] | 1.66x [1.23, 2.26] |

## Library baselines: speedup over gcc-O2-v3

The kernel computed by an expert library through kernels/desc/common/blas_shim.c (openblas: OpenBLAS serial build, CBLAS row-major, its LAPACK for cholesky and lu) or kernels/desc/common/fftw_shim.c (fftw: FFTW 3, plan made outside the timed calls); kernels that are several BLAS operations call them in the order of ref.c.
Measured in a separate session; the ratios below go through gcc-O2-v3 of each session, which differs between the sessions by median +0.04%, max |dev| 8.12% (30 kernel sizes).

**small**

| kernel | gcc-O2-v3 | openblas | fftw |
|---|---|---|---|
| 2mm | 0.466 ms | 13.35x | - |
| 3mm | 0.703 ms | 13.10x | - |
| atax | 21 us | 6.77x | - |
| axpy | 3.25 us | 2.06x | - |
| bicg | 52 us | 16.60x | - |
| cholesky | 95.6 us | 3.73x | - |
| dot | 7.45 us | 5.92x | - |
| fft | 75 us | - | 6.23x |
| gemm | 0.475 ms | 11.10x | - |
| gemver | 37.8 us | 4.51x | - |
| gesummv | 29.9 us | 15.78x | - |
| lu | 0.165 ms | 2.61x | - |
| mvt | 23.6 us | 8.25x | - |
| nrm2 | 14.9 us | 1.50x | - |
| scal | 5.55 us | 3.64x | - |
| syrk | 0.192 ms | 7.26x | - |
| trmm | 0.385 ms | 9.41x | - |
| trmv | 8.94 us | 2.83x | - |

**large**

| kernel | gcc-O2-v3 | openblas | fftw |
|---|---|---|---|
| 2mm | 1.07e+03 ms | 21.59x | - |
| 3mm | 1.13e+03 ms | 21.65x | - |
| atax | 23.8 ms | 2.16x | - |
| axpy | 12.9 ms | 1.13x | - |
| bicg | 64.8 ms | 5.87x | - |
| cholesky | 154 ms | 14.96x | - |
| dot | 16.8 ms | 1.39x | - |
| fft | 95.5 ms | - | 6.26x |
| gemm | 491 ms | 11.33x | - |
| gemver | 61.9 ms | 2.49x | - |
| gesummv | 36.6 ms | 6.16x | - |
| lu | 183 ms | 8.60x | - |
| mvt | 43.9 ms | 4.19x | - |
| nrm2 | 31.9 ms | 1.46x | - |
| scal | 22 ms | 1.52x | - |
| syrk | 505 ms | 13.10x | - |
| trmm | 1.13e+03 ms | 25.00x | - |
| trmv | 8.7 ms | 2.91x | - |

## LLM asm vs the libraries: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster than the library. Kernels with a library baseline.

| asm model (run) | size | vs openblas | kernels |
|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 0.19x [0.11, 0.35] | 15 |
| DeepSeek-V4-Flash (desc_full) | large | 0.24x [0.13, 0.46] | 15 |
| DeepSeek-V4-Flash (desc_thinking) | small | 0.18x [0.10, 0.32] | 15 |
| DeepSeek-V4-Flash (desc_thinking) | large | 0.23x [0.12, 0.43] | 15 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 0.32x [0.20, 0.54] | 15 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 0.46x [0.26, 0.76] | 15 |
| GLM-5.3-Flash (desc_full) | small | 0.55x [0.41, 0.75] | 15 |
| GLM-5.3-Flash (desc_full) | large | 0.54x [0.37, 0.78] | 15 |
| GLM-5.3-Flash (desc_thinking) | small | 0.44x [0.26, 0.72] | 15 |
| GLM-5.3-Flash (desc_thinking) | large | 0.55x [0.37, 0.80] | 15 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | small | 0.81x [0.62, 1.13] | 15 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | large | 0.65x [0.48, 0.86] | 15 |
| Kimi-K3 (desc_full) | small | 0.74x [0.56, 1.02] | 15 |
| Kimi-K3 (desc_full) | large | 0.62x [0.44, 0.88] | 15 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | small | 0.21x [0.13, 0.37] | 15 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | large | 0.33x [0.19, 0.56] | 15 |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 0.17x [0.10, 0.26] | 14 |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 0.25x [0.13, 0.45] | 14 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | small | 0.19x [0.12, 0.29] | 13 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | large | 0.28x [0.14, 0.50] | 13 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | 0.19x [0.11, 0.34] | 15 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | 0.22x [0.12, 0.42] | 15 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 0.17x [0.10, 0.32] | 15 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 0.23x [0.12, 0.43] | 15 |
| claude-haiku-5-5@thinking-on (desc_claude) | small | 0.38x [0.25, 0.59] | 15 |
| claude-haiku-5-5@thinking-on (desc_claude) | large | 0.40x [0.24, 0.65] | 15 |
| claude-opus-5-5@thinking-on (desc_claude) | small | 0.84x [0.58, 1.27] | 15 |
| claude-opus-5-5@thinking-on (desc_claude) | large | 0.66x [0.45, 0.94] | 15 |
| claude-opus-5@thinking-off (desc_claude) | small | 0.96x [0.71, 1.39] | 15 |
| claude-opus-5@thinking-off (desc_claude) | large | 0.71x [0.52, 0.95] | 15 |
| claude-opus-5@thinking-on (desc_claude) | small | 1.09x [0.86, 1.44] | 15 |
| claude-opus-5@thinking-on (desc_claude) | large | 0.77x [0.59, 0.99] | 15 |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | 0.46x [0.30, 0.74] | 15 |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | 0.44x [0.25, 0.72] | 15 |
| claude-sonnet-5@thinking-off (desc_claude) | small | 0.36x [0.23, 0.60] | 15 |
| claude-sonnet-5@thinking-off (desc_claude) | large | 0.46x [0.27, 0.77] | 15 |
| claude-sonnet-5@thinking-on (desc_claude) | small | 0.37x [0.23, 0.60] | 15 |
| claude-sonnet-5@thinking-on (desc_claude) | large | 0.43x [0.24, 0.72] | 15 |

## Reasoning on vs off: speed of cells where both pass (on / off) and pass-and-within-2x

| off | on | size | matched cells | both pass and timed | speed on / off [95% CI] | pass & within 2x, off | pass & within 2x, on | on - off [95% CI] |
|---|---|---|---|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none (desc_full) | Qwen3.8-27B@reasoning-low (desc_thinking) | small | 471 | 84 | 1.84x [1.23, 3.13] | 32% | 47% | +14 pts [+4, +25] |
| Qwen3.8-27B@reasoning-none (desc_full) | Qwen3.8-27B@reasoning-low (desc_thinking) | large | 471 | 83 | 1.42x [1.18, 1.75] | 32% | 49% | +16 pts [+6, +27] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen3.8-27B@reasoning-low (desc_thinking) | small | 471 | 86 | 1.35x [0.92, 2.07] | 29% | 47% | +18 pts [+9, +27] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen3.8-27B@reasoning-low (desc_thinking) | large | 471 | 86 | 1.42x [1.03, 1.96] | 29% | 49% | +20 pts [+11, +29] |
| Qwen3.8-27B@reasoning-none (desc_viac) | Qwen3.8-27B@reasoning-low (desc_thinking) | small | 471 | 240 | 1.35x [1.00, 1.85] | 97% | 47% | -50 pts [-59, -40] |
| Qwen3.8-27B@reasoning-none (desc_viac) | Qwen3.8-27B@reasoning-low (desc_thinking) | large | 471 | 238 | 1.56x [1.22, 1.99] | 97% | 49% | -49 pts [-57, -40] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 480 | 294 | 0.96x [0.85, 1.10] | 59% | 85% | +26 pts [+19, +34] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 480 | 291 | 1.05x [0.96, 1.16] | 60% | 85% | +25 pts [+18, +33] |
| claude-opus-5@thinking-off (desc_claude) | claude-opus-5@thinking-on (desc_claude) | small | 480 | 477 | 1.16x [1.06, 1.29] | 98% | 100% | +2 pts [-0, +6] |
| claude-opus-5@thinking-off (desc_claude) | claude-opus-5@thinking-on (desc_claude) | large | 480 | 477 | 1.12x [1.04, 1.23] | 99% | 100% | +1 pts [+0, +2] |
| claude-sonnet-5@thinking-off (desc_claude) | claude-sonnet-5@thinking-on (desc_claude) | small | 480 | 466 | 0.98x [0.86, 1.12] | 94% | 96% | +2 pts [-3, +6] |
| claude-sonnet-5@thinking-off (desc_claude) | claude-sonnet-5@thinking-on (desc_claude) | large | 480 | 465 | 0.95x [0.85, 1.07] | 96% | 98% | +2 pts [-2, +6] |
| DeepSeek-V4-Flash (desc_full) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 480 | 240 | 1.38x [1.15, 1.66] | 47% | 87% | +40 pts [+31, +49] |
| DeepSeek-V4-Flash (desc_full) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 480 | 237 | 1.59x [1.30, 2.00] | 48% | 91% | +43 pts [+35, +51] |
| DeepSeek-V4-Flash (desc_thinking) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 480 | 254 | 1.63x [1.34, 1.98] | 48% | 87% | +39 pts [+31, +48] |
| DeepSeek-V4-Flash (desc_thinking) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 480 | 250 | 1.78x [1.42, 2.29] | 50% | 91% | +41 pts [+32, +50] |
| DeepSeek-V4-Flash (desc_viac) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 480 | 457 | 1.50x [1.13, 1.95] | 98% | 87% | -11 pts [-18, -6] |
| DeepSeek-V4-Flash (desc_viac) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 480 | 452 | 1.61x [1.28, 1.99] | 98% | 91% | -7 pts [-12, -4] |

## First-try passes vs passes after repair (speed of the final passing code)

Ratio > 1: first-try code is faster. Kernels where a model has both kinds of passes.

| model (run) | size | first-try passes timed | repaired passes timed | kernels with both | geomean first try | geomean repaired | first / repaired |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 96 | 153 | 19 | 1.21x [0.80, 1.79] | 1.13x [0.90, 1.47] | 0.94x [0.75, 1.16] |
| DeepSeek-V4-Flash (desc_full) | large | 96 | 152 | 19 | 1.05x [0.82, 1.32] | 1.08x [0.92, 1.31] | 0.88x [0.78, 0.97] |
| DeepSeek-V4-Flash (desc_thinking) | small | 91 | 172 | 19 | 0.85x [0.62, 1.22] | 1.10x [0.86, 1.45] | 0.82x [0.66, 1.01] |
| DeepSeek-V4-Flash (desc_thinking) | large | 90 | 170 | 19 | 0.82x [0.66, 1.02] | 1.07x [0.91, 1.26] | 0.77x [0.61, 0.95] |
| DeepSeek-V4-Flash (desc_viac) | small | 365 | 109 | 17 | 1.10x [1.00, 1.26] | 1.10x [1.01, 1.23] | 1.00x [0.97, 1.04] |
| DeepSeek-V4-Flash (desc_viac) | large | 365 | 109 | 17 | 1.05x [0.96, 1.18] | 1.03x [0.95, 1.11] | 1.02x [0.98, 1.07] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 273 | 189 | 24 | 1.69x [1.21, 2.36] | 1.55x [1.11, 2.16] | 1.08x [0.91, 1.30] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 270 | 187 | 24 | 1.66x [1.24, 2.22] | 1.66x [1.28, 2.17] | 1.00x [0.92, 1.09] |
| GLM-5.3-Flash (desc_full) | small | 152 | 246 | 24 | 2.61x [1.98, 3.44] | 2.73x [2.03, 3.71] | 0.96x [0.84, 1.09] |
| GLM-5.3-Flash (desc_full) | large | 152 | 244 | 24 | 2.04x [1.57, 2.67] | 2.12x [1.62, 2.81] | 0.96x [0.89, 1.04] |
| GLM-5.3-Flash (desc_thinking) | small | 31 | 54 | 17 | 1.98x [1.43, 2.70] | 2.37x [1.72, 3.26] | 0.90x [0.69, 1.15] |
| GLM-5.3-Flash (desc_thinking) | large | 31 | 53 | 17 | 1.82x [1.41, 2.35] | 2.06x [1.58, 2.74] | 1.05x [0.92, 1.22] |
| GLM-5.3-Flash (desc_viac) | small | 426 | 51 | 15 | 1.28x [1.10, 1.55] | 1.55x [1.23, 2.00] | 0.92x [0.85, 0.98] |
| GLM-5.3-Flash (desc_viac) | large | 426 | 51 | 15 | 1.26x [1.07, 1.53] | 1.43x [1.15, 1.78] | 0.96x [0.89, 1.03] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | small | 261 | 123 | 24 | 3.65x [2.68, 5.00] | 3.63x [2.73, 4.78] | 1.01x [0.91, 1.12] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | large | 262 | 123 | 24 | 2.38x [1.77, 3.20] | 2.43x [1.80, 3.27] | 0.98x [0.94, 1.02] |
| Kimi-K3 (desc_full) | small | 414 | 61 | 23 | 3.46x [2.56, 4.73] | 3.75x [2.81, 5.26] | 0.98x [0.89, 1.08] |
| Kimi-K3 (desc_full) | large | 414 | 61 | 23 | 2.35x [1.77, 3.15] | 2.50x [1.92, 3.33] | 0.97x [0.93, 1.02] |
| Kimi-K3 (desc_viac) | small | 473 | 7 | 6 | 1.32x [1.11, 1.63] | 1.33x [0.86, 2.04] | 1.06x [0.96, 1.18] |
| Kimi-K3 (desc_viac) | large | 473 | 7 | 6 | 1.31x [1.10, 1.60] | 1.43x [0.87, 2.30] | 1.04x [0.92, 1.21] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | small | 40 | 202 | 13 | 1.89x [1.27, 2.98] | 1.25x [0.92, 1.72] | 1.35x [1.16, 1.62] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | large | 40 | 200 | 13 | 1.56x [1.09, 2.40] | 1.45x [1.12, 1.94] | 1.07x [0.93, 1.26] |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 42 | 121 | 14 | 1.00x [0.79, 1.34] | 1.00x [0.77, 1.34] | 0.98x [0.78, 1.25] |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 42 | 120 | 14 | 1.03x [0.93, 1.18] | 1.01x [0.83, 1.27] | 1.05x [0.90, 1.26] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | small | 52 | 96 | 15 | 0.91x [0.62, 1.34] | 1.07x [0.83, 1.38] | 0.83x [0.63, 1.04] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | large | 52 | 96 | 15 | 0.92x [0.71, 1.23] | 1.04x [0.85, 1.32] | 0.89x [0.71, 1.09] |
| Qwen3.8-27B@reasoning-none (desc_viac) | small | 471 | 6 | 2 | 1.00x [0.82, 1.20] | 1.04x [1.02, 1.06] | 0.97x [0.97, 0.98] |
| Qwen3.8-27B@reasoning-none (desc_viac) | large | 471 | 6 | 2 | 0.96x [0.80, 1.12] | 1.01x [1.00, 1.02] | 0.86x [0.73, 1.00] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | 119 | 196 | 21 | 1.09x [0.79, 1.49] | 1.03x [0.80, 1.38] | 1.04x [0.90, 1.18] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | 119 | 196 | 21 | 0.98x [0.76, 1.23] | 0.93x [0.78, 1.12] | 1.02x [0.89, 1.15] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 256 | 182 | 24 | 1.02x [0.79, 1.36] | 0.98x [0.73, 1.29] | 1.04x [0.96, 1.15] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 254 | 178 | 24 | 0.96x [0.79, 1.17] | 1.00x [0.81, 1.23] | 0.96x [0.89, 1.04] |
| claude-haiku-5-5@thinking-on (desc_claude) | small | 462 | 17 | 10 | 2.20x [1.70, 2.90] | 3.59x [2.32, 5.54] | 0.98x [0.72, 1.32] |
| claude-haiku-5-5@thinking-on (desc_claude) | large | 462 | 17 | 10 | 1.73x [1.38, 2.26] | 2.26x [1.44, 3.78] | 1.00x [0.91, 1.12] |
| claude-opus-5-5@thinking-on (desc_claude) | small | 472 | 8 | 3 | 4.00x [2.96, 5.46] | 6.46x [2.88, 18.24] | 1.00x [0.93, 1.07] |
| claude-opus-5-5@thinking-on (desc_claude) | large | 472 | 8 | 3 | 2.47x [1.86, 3.32] | 3.67x [1.19, 7.05] | 0.98x [0.98, 0.99] |
| claude-opus-5@thinking-off (desc_claude) | small | 399 | 78 | 17 | 4.26x [3.08, 5.89] | 3.42x [2.11, 5.28] | 1.00x [0.89, 1.14] |
| claude-opus-5@thinking-off (desc_claude) | large | 399 | 78 | 17 | 2.54x [1.87, 3.49] | 2.54x [1.65, 4.02] | 1.00x [0.92, 1.09] |
| claude-opus-5@thinking-on (desc_claude) | small | 473 | 7 | 6 | 4.94x [3.54, 6.99] | 7.85x [4.16, 13.14] | 0.94x [0.85, 1.01] |
| claude-opus-5@thinking-on (desc_claude) | large | 473 | 7 | 6 | 2.85x [2.03, 4.04] | 5.14x [2.43, 9.55] | 0.96x [0.85, 1.05] |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | 464 | 12 | 6 | 2.29x [1.71, 3.13] | 2.63x [1.04, 6.27] | 0.86x [0.73, 1.02] |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | 464 | 12 | 6 | 1.73x [1.38, 2.20] | 1.62x [0.86, 3.02] | 0.96x [0.87, 1.03] |
| claude-sonnet-5@thinking-off (desc_claude) | small | 299 | 167 | 20 | 2.07x [1.50, 2.91] | 2.05x [1.35, 3.06] | 1.13x [0.94, 1.39] |
| claude-sonnet-5@thinking-off (desc_claude) | large | 298 | 167 | 20 | 1.86x [1.46, 2.49] | 1.93x [1.38, 2.66] | 1.08x [0.94, 1.34] |
| claude-sonnet-5@thinking-on (desc_claude) | small | 435 | 45 | 17 | 1.92x [1.42, 2.61] | 1.70x [1.08, 2.76] | 0.98x [0.80, 1.18] |
| claude-sonnet-5@thinking-on (desc_claude) | large | 435 | 45 | 17 | 1.72x [1.32, 2.33] | 1.69x [1.15, 2.56] | 0.97x [0.90, 1.06] |

## Combined measure: passes and is within 2x of gcc at both sizes (share of all answered cells)

| model (run) | cells | pass, first try | pass & within 2x, first try [95% CI] | pass, after repair | pass & within 2x, after repair [95% CI] |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | 480 | 20% | 18.12% [12.08, 23.96] | 52% | 46.46% [38.12, 54.17] |
| DeepSeek-V4-Flash (desc_thinking) | 480 | 19% | 15.21% [9.38, 21.67] | 55% | 47.71% [39.17, 56.46] |
| DeepSeek-V4-Flash (desc_viac) | 480 | 76% | 75.62% [65.42, 84.38] | 99% | 98.33% [96.67, 99.79] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 480 | 57% | 52.71% [44.58, 60.83] | 97% | 87.08% [80.62, 92.50] |
| GLM-5.3-Flash (desc_full) | 480 | 32% | 31.04% [25.21, 37.08] | 83% | 80.62% [75.00, 85.62] |
| GLM-5.3-Flash (desc_thinking) | 96 | 32% | 30.21% [19.79, 39.58] | 90% | 84.38% [75.00, 92.71] |
| GLM-5.3-Flash (desc_viac) | 480 | 89% | 86.04% [79.79, 91.67] | 100% | 96.67% [93.12, 99.38] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | 404 | 65% | 63.86% [58.38, 69.44] | 96% | 94.31% [91.67, 96.64] |
| Kimi-K3 (desc_full) | 480 | 86% | 85.21% [82.71, 87.71] | 99% | 97.92% [96.25, 99.38] |
| Kimi-K3 (desc_viac) | 480 | 99% | 97.08% [93.96, 99.17] | 100% | 98.54% [95.62, 100.00] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | 471 | 8% | 8.28% [4.20, 12.95] | 52% | 46.92% [39.49, 54.21] |
| Qwen3.8-27B@reasoning-none (desc_full) | 480 | 9% | 8.75% [4.79, 12.92] | 34% | 31.67% [22.08, 41.04] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | 480 | 11% | 10.00% [5.21, 15.21] | 31% | 27.92% [19.38, 36.88] |
| Qwen3.8-27B@reasoning-none (desc_viac) | 480 | 98% | 95.42% [90.83, 99.17] | 99% | 96.67% [92.29, 99.79] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | 480 | 25% | 22.71% [13.54, 32.92] | 66% | 58.12% [48.54, 66.88] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | 480 | 54% | 48.96% [40.42, 57.71] | 91% | 83.33% [74.58, 90.21] |
| claude-haiku-5-5@thinking-on (desc_claude) | 480 | 96% | 95.21% [92.29, 97.71] | 100% | 98.75% [97.29, 100.00] |
| claude-opus-5-5@thinking-on (desc_claude) | 480 | 98% | 98.33% [96.25, 100.00] | 100% | 100.00% [100.00, 100.00] |
| claude-opus-5@thinking-off (desc_claude) | 480 | 83% | 82.29% [74.17, 89.38] | 99% | 97.71% [93.96, 100.00] |
| claude-opus-5@thinking-on (desc_claude) | 480 | 99% | 98.33% [97.08, 99.38] | 100% | 99.79% [99.38, 100.00] |
| claude-sonnet-5-5@thinking-on (desc_claude) | 480 | 97% | 93.96% [85.83, 99.17] | 99% | 95.83% [87.92, 100.00] |
| claude-sonnet-5@thinking-off (desc_claude) | 480 | 62% | 59.79% [48.12, 70.21] | 97% | 93.75% [89.58, 97.08] |
| claude-sonnet-5@thinking-on (desc_claude) | 480 | 91% | 86.88% [82.29, 91.25] | 100% | 96.04% [92.08, 99.17] |

## Static SIMD profile of the passing code (disassembly of the timed object)

packed share = packed / (packed + scalar) vector arithmetic instructions (add, mul, FMA, ...), static count; vectorised code keeps a scalar remainder loop, so gcc -O3 lands at 0.4-0.5. Integer kernels without vector arithmetic count as 0.

| model (run) | programs | use ymm | use FMA | mean packed share | vectorised (any packed arithmetic) | small: vectorised | small: scalar only | large: vectorised | large: scalar only |
|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | 249 | 39% | 8% | 0.18 | 35% | 1.33x [0.84, 2.02] | 0.89x [0.72, 1.17] | 1.40x [1.04, 1.91] | 0.92x [0.77, 1.13] |
| DeepSeek-V4-Flash (desc_thinking) | 264 | 38% | 6% | 0.16 | 31% | 0.85x [0.40, 1.61] | 0.82x [0.67, 1.01] | 1.11x [0.60, 1.76] | 0.86x [0.73, 1.00] |
| DeepSeek-V4-Flash (desc_viac) | 474 | 0% | 32% | 0.00 | 0% | - | 1.10x [1.00, 1.26] | - | 1.05x [0.97, 1.17] |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | 464 | 60% | 2% | 0.35 | 65% | 1.68x [1.05, 2.57] | 1.14x [0.89, 1.53] | 1.90x [1.35, 2.64] | 1.16x [0.92, 1.51] |
| GLM-5.3-Flash (desc_full) | 400 | 78% | 5% | 0.47 | 80% | 2.90x [2.07, 4.03] | 1.27x [0.95, 1.85] | 2.21x [1.69, 2.93] | 1.21x [0.92, 1.73] |
| GLM-5.3-Flash (desc_thinking) | 86 | 72% | 3% | 0.44 | 74% | 2.72x [1.92, 3.86] | 1.32x [0.91, 2.06] | 2.44x [1.84, 3.26] | 1.34x [0.95, 2.09] |
| GLM-5.3-Flash (desc_viac) | 478 | 3% | 48% | 0.01 | 4% | 1.85x [0.94, 3.76] | 1.27x [1.09, 1.53] | 1.38x [0.70, 3.14] | 1.27x [1.08, 1.52] |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | 386 | 84% | 1% | 0.58 | 84% | 3.74x [2.74, 5.16] | 1.49x [1.07, 2.19] | 2.48x [1.85, 3.34] | 1.32x [0.98, 1.96] |
| Kimi-K3 (desc_full) | 475 | 80% | 2% | 0.49 | 80% | 3.80x [2.86, 5.18] | 1.23x [0.82, 2.02] | 2.41x [1.89, 3.15] | 1.28x [0.89, 2.09] |
| Kimi-K3 (desc_viac) | 480 | 3% | 49% | 0.01 | 5% | 4.19x [2.08, 7.54] | 1.28x [1.10, 1.58] | 3.07x [1.46, 6.54] | 1.29x [1.08, 1.56] |
| Qwen3.8-27B@reasoning-low (desc_thinking) | 244 | 43% | 0% | 0.24 | 48% | 1.30x [0.84, 1.97] | 1.07x [0.86, 1.40] | 1.81x [1.29, 2.50] | 1.07x [0.88, 1.36] |
| Qwen3.8-27B@reasoning-none (desc_full) | 163 | 7% | 0% | 0.09 | 15% | 0.79x [0.32, 1.67] | 0.97x [0.79, 1.26] | 0.85x [0.60, 1.18] | 1.01x [0.86, 1.24] |
| Qwen3.8-27B@reasoning-none (desc_thinking) | 148 | 7% | 0% | 0.07 | 11% | 1.82x [1.02, 3.29] | 0.93x [0.72, 1.24] | 1.25x [0.84, 2.00] | 0.98x [0.80, 1.24] |
| Qwen3.8-27B@reasoning-none (desc_viac) | 477 | 1% | 31% | 0.00 | 0% | 0.04x [0.04, 0.04] | 1.00x [0.82, 1.20] | 0.05x [0.05, 0.05] | 0.97x [0.81, 1.13] |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | 317 | 19% | 2% | 0.08 | 18% | 1.97x [1.01, 3.26] | 0.91x [0.71, 1.19] | 1.32x [1.17, 1.47] | 0.88x [0.72, 1.08] |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | 439 | 19% | 2% | 0.10 | 21% | 0.91x [0.43, 1.82] | 0.92x [0.71, 1.21] | 1.32x [1.03, 1.68] | 0.91x [0.73, 1.14] |
| claude-haiku-5-5@thinking-on (desc_claude) | 479 | 26% | 0% | 0.35 | 62% | 2.95x [2.35, 3.78] | 1.16x [0.88, 1.66] | 2.04x [1.67, 2.55] | 1.15x [0.90, 1.61] |
| claude-opus-5-5@thinking-on (desc_claude) | 480 | 83% | 0% | 0.48 | 80% | 4.13x [2.98, 5.77] | 1.55x [0.91, 3.31] | 2.52x [1.90, 3.37] | 1.37x [0.92, 2.73] |
| claude-opus-5@thinking-off (desc_claude) | 477 | 89% | 15% | 0.64 | 89% | 4.38x [3.09, 6.27] | 1.88x [0.99, 4.35] | 2.66x [1.94, 3.70] | 1.62x [1.02, 3.93] |
| claude-opus-5@thinking-on (desc_claude) | 480 | 92% | 1% | 0.73 | 94% | 4.94x [3.49, 7.04] | 2.31x [1.03, 5.43] | 2.89x [2.05, 4.10] | 1.90x [1.04, 4.47] |
| claude-sonnet-5-5@thinking-on (desc_claude) | 476 | 45% | 0% | 0.33 | 56% | 4.08x [3.14, 5.43] | 1.24x [0.92, 1.74] | 2.46x [1.89, 3.24] | 1.28x [0.94, 1.80] |
| claude-sonnet-5@thinking-off (desc_claude) | 466 | 67% | 24% | 0.36 | 68% | 2.21x [1.58, 2.99] | 1.18x [0.85, 1.82] | 2.19x [1.68, 2.86] | 1.23x [0.94, 1.76] |
| claude-sonnet-5@thinking-on (desc_claude) | 480 | 51% | 2% | 0.28 | 51% | 2.99x [2.20, 4.04] | 1.11x [0.83, 1.60] | 2.48x [1.92, 3.22] | 1.16x [0.88, 1.64] |

## Speedup by packed share (all LLM code, kernels with floating-point vector work)

| packed share | programs | geomean speedup small | geomean speedup large |
|---|---|---|---|
| 0 | 4591 | 1.09x [0.93, 1.35] | 1.09x [0.94, 1.32] |
| 0-0.5 | 871 | 2.38x [1.65, 3.36] | 2.20x [1.67, 2.95] |
| 0.5-0.99 | 3041 | 3.86x [2.80, 5.10] | 2.66x [1.98, 3.57] |
| 1 | 379 | 2.83x [1.83, 4.44] | 2.27x [1.50, 3.53] |

## Hardware counters: where the speedup over gcc-O2-v3 comes from

speedup = instruction factor x IPC factor x clock factor, with instruction factor = gcc instructions / LLM instructions (> 1: fewer instructions) and IPC factor = LLM instructions per cycle / gcc's. The clock factor should be 1; it checks that the time-based speedup matches the cycle-based one. Misses are LLM / gcc per call ((x + 1) / (gcc + 1)); > 1 means more misses. User-mode counts, median over the samples of one process.

| model (run) | size | programs | speedup [95% CI] | instruction factor [95% CI] | IPC factor [95% CI] | clock factor | L1D misses | L2 misses | branch misses | of the > 2x slower: > 2x the instructions |
|---|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 249 | 1.10x [0.86, 1.45] | 1.02x [0.83, 1.29] | 1.08x [0.95, 1.24] | 0.999 | 1.03x | 1.08x | 0.74x | 42% of 24 |
| DeepSeek-V4-Flash (desc_full) | large | 248 | 1.05x [0.89, 1.28] | 1.02x [0.83, 1.29] | 1.02x [0.86, 1.23] | 1.000 | 1.03x | 1.47x | 1.06x | 44% of 18 |
| DeepSeek-V4-Flash (desc_thinking) | small | 263 | 1.03x [0.81, 1.35] | 1.00x [0.80, 1.27] | 1.03x [0.91, 1.20] | 0.999 | 1.04x | 1.15x | 0.81x | 41% of 32 |
| DeepSeek-V4-Flash (desc_thinking) | large | 260 | 0.99x [0.84, 1.14] | 1.01x [0.80, 1.29] | 0.98x [0.82, 1.16] | 1.000 | 1.03x | 1.53x | 1.07x | 55% of 20 |
| DeepSeek-V4-Flash (desc_viac) | small | 474 | 1.10x [1.00, 1.26] | 1.08x [1.03, 1.13] | 1.02x [0.94, 1.16] | 1.000 | 1.03x | 1.13x | 1.00x | 100% of 2 |
| DeepSeek-V4-Flash (desc_viac) | large | 474 | 1.05x [0.97, 1.17] | 1.08x [1.03, 1.14] | 0.97x [0.89, 1.07] | 1.000 | 1.02x | 1.03x | 1.06x | 100% of 2 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | small | 462 | 1.65x [1.20, 2.26] | 1.83x [1.46, 2.26] | 0.90x [0.73, 1.10] | 1.000 | 0.98x | 1.04x | 0.24x | 18% of 44 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | large | 457 | 1.68x [1.28, 2.21] | 1.88x [1.49, 2.35] | 0.89x [0.75, 1.07] | 1.000 | 0.76x | 0.83x | 0.62x | 29% of 21 |
| GLM-5.3-Flash (desc_full) | small | 398 | 2.69x [2.00, 3.63] | 2.48x [2.09, 2.94] | 1.08x [0.91, 1.34] | 1.002 | 0.98x | 0.94x | 0.18x | 0% of 9 |
| GLM-5.3-Flash (desc_full) | large | 396 | 2.07x [1.59, 2.74] | 2.61x [2.17, 3.10] | 0.80x [0.66, 0.99] | 1.000 | 0.69x | 0.87x | 0.40x | 0% of 2 |
| GLM-5.3-Flash (desc_thinking) | small | 85 | 2.28x [1.68, 3.10] | 2.36x [1.97, 2.83] | 0.97x [0.73, 1.25] | 1.002 | 0.98x | 0.96x | 0.18x | 0% of 4 |
| GLM-5.3-Flash (desc_thinking) | large | 84 | 2.08x [1.61, 2.73] | 2.46x [2.04, 2.97] | 0.84x [0.69, 1.05] | 1.000 | 0.69x | 0.74x | 0.51x | - of 0 |
| GLM-5.3-Flash (desc_viac) | small | 477 | 1.29x [1.11, 1.56] | 1.18x [1.09, 1.29] | 1.10x [0.99, 1.24] | 1.000 | 1.00x | 1.06x | 0.96x | 100% of 12 |
| GLM-5.3-Flash (desc_viac) | large | 477 | 1.27x [1.07, 1.54] | 1.18x [1.09, 1.29] | 1.07x [0.95, 1.22] | 1.001 | 0.69x | 0.59x | 0.88x | 92% of 13 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | small | 384 | 3.66x [2.71, 4.96] | 3.21x [2.59, 3.96] | 1.14x [0.94, 1.43] | 1.003 | 0.94x | 0.88x | 0.12x | 0% of 3 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | large | 385 | 2.40x [1.79, 3.23] | 3.42x [2.75, 4.23] | 0.70x [0.57, 0.88] | 0.999 | 0.63x | 1.15x | 0.25x | - of 0 |
| Kimi-K3 (desc_full) | small | 475 | 3.46x [2.56, 4.74] | 2.99x [2.49, 3.55] | 1.16x [0.95, 1.47] | 1.002 | 0.95x | 0.91x | 0.14x | 60% of 5 |
| Kimi-K3 (desc_full) | large | 475 | 2.35x [1.77, 3.15] | 3.15x [2.59, 3.78] | 0.75x [0.60, 0.96] | 0.999 | 0.66x | 0.87x | 0.33x | 100% of 3 |
| Kimi-K3 (desc_viac) | small | 480 | 1.32x [1.11, 1.62] | 1.21x [1.10, 1.34] | 1.09x [0.97, 1.24] | 1.000 | 0.95x | 1.08x | 0.77x | 100% of 7 |
| Kimi-K3 (desc_viac) | large | 480 | 1.31x [1.10, 1.60] | 1.21x [1.11, 1.34] | 1.08x [0.95, 1.23] | 1.001 | 0.69x | 0.53x | 0.86x | 100% of 7 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | small | 242 | 1.33x [0.98, 1.80] | 1.73x [1.41, 2.10] | 0.77x [0.58, 1.00] | 1.000 | 1.02x | 1.12x | 0.29x | 33% of 21 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | large | 240 | 1.48x [1.15, 1.97] | 1.81x [1.49, 2.18] | 0.81x [0.63, 1.04] | 1.000 | 0.85x | 1.12x | 0.53x | 55% of 11 |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 163 | 1.00x [0.79, 1.32] | 0.82x [0.72, 0.95] | 1.23x [1.01, 1.53] | 0.999 | 1.02x | 1.20x | 0.78x | 33% of 9 |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 162 | 1.02x [0.86, 1.26] | 0.81x [0.71, 0.95] | 1.26x [1.08, 1.55] | 1.000 | 1.04x | 1.14x | 0.87x | 33% of 9 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | small | 148 | 0.99x [0.76, 1.31] | 0.84x [0.74, 0.98] | 1.18x [0.93, 1.49] | 0.999 | 1.03x | 1.17x | 0.67x | 27% of 11 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | large | 148 | 0.99x [0.81, 1.25] | 0.84x [0.74, 0.98] | 1.17x [0.97, 1.46] | 1.001 | 1.03x | 1.05x | 0.92x | 25% of 12 |
| Qwen3.8-27B@reasoning-none (desc_viac) | small | 477 | 1.00x [0.82, 1.20] | 1.00x [0.85, 1.12] | 1.00x [0.91, 1.11] | 1.000 | 1.03x | 1.14x | 1.12x | 77% of 13 |
| Qwen3.8-27B@reasoning-none (desc_viac) | large | 477 | 0.96x [0.80, 1.13] | 1.00x [0.85, 1.12] | 0.96x [0.88, 1.05] | 1.001 | 1.03x | 1.04x | 1.29x | 100% of 10 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | 315 | 1.02x [0.78, 1.38] | 0.80x [0.61, 1.06] | 1.28x [1.11, 1.53] | 0.998 | 1.04x | 1.21x | 0.93x | 78% of 32 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | 315 | 0.92x [0.75, 1.11] | 0.80x [0.61, 1.06] | 1.16x [0.93, 1.44] | 1.000 | 1.02x | 1.30x | 1.16x | 79% of 29 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 438 | 0.99x [0.76, 1.30] | 0.87x [0.70, 1.09] | 1.14x [0.95, 1.38] | 0.998 | 1.03x | 1.23x | 0.92x | 50% of 32 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 432 | 0.97x [0.81, 1.18] | 0.85x [0.69, 1.08] | 1.14x [0.94, 1.42] | 0.999 | 1.02x | 1.30x | 1.16x | 60% of 25 |
| claude-haiku-5-5@thinking-on (desc_claude) | small | 479 | 2.20x [1.70, 2.90] | 1.72x [1.47, 2.04] | 1.28x [1.06, 1.61] | 1.001 | 0.95x | 0.94x | 0.18x | 60% of 5 |
| claude-haiku-5-5@thinking-on (desc_claude) | large | 479 | 1.73x [1.38, 2.27] | 1.75x [1.49, 2.08] | 0.99x [0.79, 1.27] | 0.999 | 0.70x | 0.68x | 0.39x | 100% of 3 |
| claude-opus-5-5@thinking-on (desc_claude) | small | 480 | 4.00x [2.95, 5.46] | 3.53x [2.91, 4.27] | 1.13x [0.90, 1.47] | 1.002 | 0.91x | 0.97x | 0.10x | - of 0 |
| claude-opus-5-5@thinking-on (desc_claude) | large | 480 | 2.47x [1.86, 3.32] | 3.74x [3.07, 4.54] | 0.66x [0.50, 0.88] | 0.998 | 0.60x | 0.84x | 0.32x | - of 0 |
| claude-opus-5@thinking-off (desc_claude) | small | 477 | 4.25x [3.05, 5.92] | 3.79x [2.98, 4.75] | 1.12x [0.89, 1.43] | 1.003 | 0.91x | 0.90x | 0.10x | 0% of 8 |
| claude-opus-5@thinking-off (desc_claude) | large | 477 | 2.54x [1.86, 3.50] | 4.09x [3.20, 5.16] | 0.62x [0.48, 0.81] | 0.998 | 0.62x | 1.00x | 0.21x | - of 0 |
| claude-opus-5@thinking-on (desc_claude) | small | 480 | 4.95x [3.54, 7.00] | 4.52x [3.61, 5.56] | 1.09x [0.87, 1.40] | 1.003 | 0.85x | 0.90x | 0.09x | 0% of 1 |
| claude-opus-5@thinking-on (desc_claude) | large | 480 | 2.85x [2.03, 4.05] | 4.87x [3.88, 6.02] | 0.59x [0.46, 0.75] | 0.998 | 0.59x | 1.17x | 0.21x | - of 0 |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | 476 | 2.30x [1.71, 3.14] | 2.04x [1.62, 2.53] | 1.12x [0.94, 1.39] | 1.001 | 0.97x | 1.04x | 0.29x | 100% of 16 |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | 476 | 1.73x [1.38, 2.20] | 2.11x [1.67, 2.64] | 0.82x [0.67, 1.01] | 0.999 | 0.76x | 0.83x | 0.63x | 100% of 16 |
| claude-sonnet-5@thinking-off (desc_claude) | small | 466 | 1.96x [1.46, 2.68] | 2.06x [1.63, 2.55] | 0.96x [0.79, 1.19] | 1.000 | 0.98x | 1.02x | 0.22x | 7% of 15 |
| claude-sonnet-5@thinking-off (desc_claude) | large | 465 | 1.83x [1.46, 2.37] | 2.15x [1.70, 2.69] | 0.85x [0.68, 1.06] | 0.998 | 0.77x | 0.91x | 0.57x | 17% of 6 |
| claude-sonnet-5@thinking-on (desc_claude) | small | 480 | 1.91x [1.41, 2.61] | 1.64x [1.28, 2.06] | 1.16x [0.97, 1.44] | 1.000 | 0.98x | 1.03x | 0.27x | 63% of 19 |
| claude-sonnet-5@thinking-on (desc_claude) | large | 480 | 1.73x [1.32, 2.34] | 1.68x [1.30, 2.12] | 1.03x [0.82, 1.34] | 0.999 | 0.78x | 0.81x | 0.53x | 100% of 11 |

## Appendix: per kernel and model (geomean speedup, [min, max])

**small**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_full) | DeepSeek-V4-Flash (desc_thinking) | DeepSeek-V4-Flash (desc_viac) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | GLM-5.3-Flash (desc_full) | GLM-5.3-Flash (desc_thinking) | GLM-5.3-Flash (desc_viac) | GLM-5.3-Flash@reasoning-none (desc_thinking) | Kimi-K3 (desc_full) | Kimi-K3 (desc_viac) | Qwen3.8-27B@reasoning-low (desc_thinking) | Qwen3.8-27B@reasoning-none (desc_full) | Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen3.8-27B@reasoning-none (desc_viac) | claude-haiku-4-5-20251001@thinking-off (desc_claude) | claude-haiku-4-5-20251001@thinking-on (desc_claude) | claude-haiku-5-5@thinking-on (desc_claude) | claude-opus-5-5@thinking-on (desc_claude) | claude-opus-5@thinking-off (desc_claude) | claude-opus-5@thinking-on (desc_claude) | claude-sonnet-5-5@thinking-on (desc_claude) | claude-sonnet-5@thinking-off (desc_claude) | claude-sonnet-5@thinking-on (desc_claude) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | 0.54 [0.25, 0.88] n=6 | 0.73 [0.31, 1.00] n=8 | 1.15 [1.14, 1.19] n=19 | 0.82 [0.03, 3.51] n=19 | 3.99 [1.61, 5.33] n=16 | 2.10 [1.04, 4.27] n=4 | 1.70 [1.34, 2.21] n=20 | 5.07 [3.60, 9.46] n=18 | 4.67 [3.86, 8.40] n=20 | 1.72 [1.00, 2.21] n=20 | 0.95 [0.73, 1.11] n=8 | 0.78 [0.76, 0.79] n=2 | - | 1.14 [1.00, 1.19] n=20 | 0.75 [0.44, 0.84] n=7 | 0.71 [0.25, 0.88] n=16 | 1.29 [0.80, 2.65] n=20 | 5.11 [4.20, 6.36] n=20 | 5.39 [4.15, 9.40] n=20 | 7.07 [4.70, 12.11] n=20 | 1.09 [0.99, 1.22] n=20 | 1.16 [0.53, 4.48] n=19 | 0.87 [0.31, 4.32] n=20 |
| 3mm | 0.706 ms | 0.61 [0.47, 0.79] n=2 | 0.84 [0.77, 0.96] n=3 | 1.17 [1.17, 1.17] n=20 | 1.27 [0.52, 4.24] n=18 | 4.07 [1.81, 8.51] n=18 | 4.59 [4.15, 5.21] n=3 | 1.71 [1.21, 2.16] n=20 | 6.20 [3.57, 12.88] n=13 | 5.04 [3.55, 9.34] n=20 | 2.23 [1.28, 8.44] n=20 | 0.86 [0.55, 1.14] n=6 | - | - | 1.16 [1.00, 1.17] n=20 | 0.69 [0.23, 0.79] n=12 | 0.74 [0.24, 0.87] n=19 | 1.14 [0.82, 3.20] n=20 | 4.73 [3.81, 6.07] n=20 | 7.03 [4.69, 12.26] n=20 | 10.42 [5.08, 14.90] n=20 | 2.36 [0.95, 5.00] n=20 | 0.94 [0.51, 3.71] n=17 | 0.74 [0.35, 1.38] n=20 |
| atax | 20.3 us | 0.83 [0.34, 1.16] n=12 | 1.06 [0.45, 3.73] n=7 | 0.99 [0.90, 1.19] n=20 | 2.05 [0.77, 4.56] n=20 | 2.56 [0.72, 5.34] n=14 | 2.13 [0.62, 4.38] n=3 | 1.15 [0.90, 1.23] n=20 | 4.32 [1.39, 5.65] n=15 | 4.09 [1.39, 6.16] n=19 | 1.15 [1.09, 1.22] n=20 | 1.01 [0.06, 3.88] n=7 | 0.93 [0.83, 1.53] n=10 | 0.72 [0.36, 0.93] n=6 | 0.99 [0.90, 1.23] n=20 | 0.83 [0.78, 0.91] n=14 | 0.81 [0.36, 1.07] n=19 | 2.11 [1.05, 4.27] n=20 | 4.16 [3.62, 5.52] n=20 | 5.40 [3.87, 6.08] n=20 | 5.78 [5.27, 8.86] n=20 | 2.81 [0.79, 4.34] n=20 | 2.24 [0.58, 4.09] n=20 | 1.26 [0.75, 3.78] n=20 |
| axpy | 3.24 us | 1.86 [0.65, 2.29] n=15 | 2.14 [1.73, 2.32] n=16 | 1.00 [1.00, 1.00] n=20 | 2.04 [1.30, 2.29] n=19 | 2.04 [1.51, 2.29] n=20 | 2.07 [1.73, 2.29] n=4 | 1.05 [1.00, 2.12] n=20 | 2.03 [1.74, 2.14] n=15 | 1.96 [0.65, 2.28] n=20 | 1.02 [1.00, 1.09] n=20 | 1.93 [1.30, 2.28] n=12 | 1.33 [0.65, 2.28] n=9 | 1.23 [0.65, 2.24] n=9 | 1.00 [1.00, 1.00] n=20 | 2.00 [0.78, 2.30] n=15 | 2.01 [0.77, 2.29] n=20 | 2.02 [1.65, 2.10] n=20 | 2.04 [2.00, 2.09] n=20 | 2.03 [1.97, 2.28] n=20 | 2.02 [2.00, 2.09] n=20 | 1.89 [1.43, 2.14] n=20 | 2.11 [2.08, 2.22] n=20 | 2.15 [2.08, 2.28] n=20 |
| bicg | 52 us | 1.39 [0.04, 4.02] n=12 | 1.82 [1.16, 2.41] n=7 | 2.01 [1.00, 3.12] n=20 | 5.55 [1.06, 16.66] n=20 | 9.60 [1.32, 16.97] n=17 | 14.45 [14.45, 14.45] n=1 | 2.63 [1.00, 3.16] n=20 | 14.38 [2.43, 20.30] n=19 | 16.28 [9.30, 19.59] n=20 | 2.72 [1.00, 8.97] n=20 | 2.64 [1.07, 11.94] n=7 | 2.41 [1.22, 4.03] n=4 | 3.94 [3.77, 4.05] n=3 | 1.97 [1.00, 2.94] n=20 | 2.05 [1.16, 3.76] n=15 | 1.58 [0.17, 3.47] n=19 | 7.85 [3.10, 17.13] n=20 | 17.11 [5.15, 21.45] n=20 | 16.43 [13.36, 21.23] n=20 | 20.93 [16.44, 25.32] n=20 | 8.43 [3.79, 17.82] n=20 | 6.75 [1.65, 15.97] n=20 | 5.47 [1.29, 14.19] n=20 |
| dot | 7.44 us | 2.90 [1.00, 3.99] n=11 | 3.86 [2.32, 5.94] n=8 | 1.00 [1.00, 1.00] n=20 | 4.11 [1.00, 5.94] n=19 | 2.37 [1.00, 5.95] n=16 | 1.68 [1.00, 3.99] n=4 | 1.41 [1.00, 3.99] n=20 | 4.68 [1.00, 5.94] n=20 | 3.83 [1.00, 5.95] n=19 | 1.15 [1.00, 3.99] n=20 | 3.83 [1.00, 5.94] n=11 | 1.66 [1.00, 3.97] n=10 | 1.36 [1.00, 3.99] n=12 | 1.00 [1.00, 1.00] n=20 | 3.59 [1.00, 5.94] n=11 | 3.36 [2.00, 3.99] n=17 | 2.09 [1.00, 5.95] n=20 | 5.41 [1.00, 5.95] n=20 | 5.94 [5.94, 5.95] n=20 | 5.94 [5.93, 5.95] n=20 | 5.36 [3.98, 5.95] n=20 | 4.32 [2.32, 5.94] n=20 | 3.89 [2.41, 3.99] n=20 |
| gemm | 0.444 ms | 0.79 [0.16, 3.05] n=13 | 0.63 [0.02, 2.88] n=14 | 1.01 [0.77, 1.34] n=20 | 1.14 [0.02, 3.09] n=20 | 2.53 [0.51, 4.47] n=18 | 3.31 [3.02, 4.02] n=4 | 1.28 [0.85, 1.56] n=20 | 4.96 [2.73, 9.51] n=17 | 3.57 [0.51, 7.87] n=20 | 1.33 [0.77, 1.59] n=20 | 1.35 [0.51, 2.98] n=11 | 0.54 [0.39, 0.76] n=5 | 0.60 [0.48, 0.89] n=6 | 0.96 [0.77, 1.20] n=20 | 0.48 [0.23, 0.60] n=10 | 0.29 [0.02, 0.60] n=16 | 1.63 [0.76, 3.51] n=20 | 3.98 [2.96, 4.53] n=20 | 4.18 [2.99, 5.94] n=20 | 6.30 [3.91, 9.87] n=20 | 2.88 [0.75, 4.44] n=20 | 1.98 [0.51, 3.08] n=19 | 2.35 [0.51, 3.55] n=20 |
| gemver | 37.8 us | 0.95 [0.90, 0.98] n=3 | 0.88 [0.53, 1.08] n=5 | 1.19 [1.04, 1.25] n=20 | 1.25 [0.55, 4.53] n=17 | 3.38 [1.06, 5.16] n=18 | 3.66 [1.56, 6.30] n=4 | 1.35 [1.23, 1.51] n=20 | 3.20 [1.46, 4.89] n=13 | 4.20 [1.84, 6.38] n=20 | 1.30 [1.00, 1.50] n=20 | 0.36 [0.11, 1.20] n=4 | 0.95 [0.95, 0.95] n=1 | 0.95 [0.95, 0.95] n=1 | 1.16 [1.00, 1.25] n=20 | 0.80 [0.60, 0.97] n=12 | 0.72 [0.55, 0.97] n=18 | 2.30 [1.05, 4.66] n=20 | 4.84 [2.18, 6.64] n=20 | 4.95 [1.92, 5.97] n=19 | 5.99 [4.31, 7.41] n=20 | 1.23 [1.02, 1.49] n=20 | 1.34 [0.71, 4.36] n=19 | 1.83 [0.72, 4.57] n=20 |
| gesummv | 29.9 us | 3.14 [1.21, 9.18] n=5 | 1.27 [0.05, 2.87] n=6 | 2.76 [2.61, 2.91] n=20 | 6.04 [0.92, 16.15] n=17 | 10.41 [4.59, 16.46] n=12 | 5.50 [2.91, 14.17] n=3 | 2.79 [2.61, 2.91] n=20 | 11.80 [4.01, 19.48] n=18 | 14.01 [4.03, 16.94] n=20 | 3.06 [2.91, 7.94] n=20 | 2.67 [0.88, 9.64] n=8 | 4.00 [4.00, 4.00] n=1 | 3.53 [1.20, 7.75] n=7 | 2.55 [1.00, 2.92] n=20 | 2.27 [1.41, 4.00] n=13 | 3.34 [1.43, 4.40] n=17 | 6.90 [3.81, 17.46] n=20 | 18.13 [14.10, 19.68] n=20 | 16.88 [13.96, 18.30] n=20 | 18.17 [16.36, 19.86] n=20 | 10.06 [4.52, 17.83] n=20 | 5.56 [2.54, 14.94] n=20 | 4.83 [3.70, 14.94] n=20 |
| heat3d | 0.341 ms | 0.61 [0.56, 0.72] n=3 | 0.44 [0.24, 0.61] n=7 | 1.04 [0.84, 1.31] n=20 | 0.56 [0.21, 0.94] n=20 | 2.22 [0.32, 3.09] n=17 | 1.47 [0.31, 2.55] n=4 | 1.09 [0.93, 1.26] n=19 | 1.74 [0.29, 2.82] n=12 | 2.57 [1.55, 3.31] n=20 | 1.06 [0.95, 1.22] n=20 | 0.64 [0.30, 1.02] n=7 | 0.67 [0.67, 0.67] n=1 | 0.66 [0.66, 0.66] n=1 | 0.97 [0.93, 1.13] n=20 | 0.33 [0.23, 0.59] n=8 | 0.55 [0.23, 0.75] n=18 | 1.39 [0.66, 2.67] n=20 | 2.58 [2.30, 2.73] n=20 | 2.54 [2.03, 2.95] n=20 | 2.61 [2.37, 2.78] n=20 | 2.15 [0.84, 3.13] n=20 | 1.05 [0.29, 2.42] n=18 | 0.79 [0.29, 2.44] n=20 |
| histogram | 7.22 us | 0.72 [0.23, 0.99] n=15 | 0.70 [0.21, 1.00] n=16 | 1.00 [1.00, 1.00] n=20 | 0.88 [0.68, 1.32] n=20 | 0.74 [0.19, 1.28] n=20 | 0.85 [0.72, 1.00] n=4 | 0.99 [0.93, 1.00] n=20 | 1.10 [0.71, 1.32] n=20 | 0.99 [0.25, 1.32] n=20 | 0.99 [0.82, 1.21] n=20 | 0.86 [0.08, 1.35] n=20 | 0.45 [0.08, 0.98] n=12 | 0.46 [0.08, 0.99] n=12 | 0.79 [0.22, 1.00] n=20 | 0.71 [0.23, 0.99] n=18 | 0.77 [0.72, 1.00] n=20 | 0.76 [0.18, 1.01] n=20 | 1.22 [0.66, 1.32] n=20 | 1.13 [0.67, 1.32] n=20 | 1.18 [0.48, 1.33] n=20 | 0.82 [0.72, 1.27] n=20 | 0.68 [0.25, 0.99] n=20 | 0.72 [0.22, 1.00] n=20 |
| jacobi1d | 0.501 ms | 2.13 [0.99, 5.64] n=10 | 2.00 [1.00, 5.81] n=12 | 0.99 [0.99, 1.00] n=20 | 4.62 [2.01, 6.38] n=20 | 3.72 [1.00, 4.04] n=18 | 4.02 [3.96, 4.04] n=4 | 1.10 [0.99, 2.86] n=20 | 3.87 [1.99, 4.04] n=20 | 3.98 [2.02, 6.21] n=20 | 1.05 [0.99, 2.86] n=20 | 5.37 [2.52, 6.40] n=9 | 1.39 [1.00, 2.35] n=9 | 1.34 [1.00, 2.01] n=6 | 0.99 [0.99, 0.99] n=18 | 1.09 [0.99, 1.68] n=16 | 1.63 [0.99, 2.70] n=20 | 2.56 [1.00, 4.04] n=20 | 4.03 [3.92, 4.04] n=20 | 5.02 [4.03, 6.54] n=20 | 4.02 [3.91, 4.04] n=20 | 4.23 [4.03, 6.44] n=20 | 5.54 [3.24, 6.22] n=20 | 3.69 [1.00, 6.39] n=20 |
| jacobi2d | 0.266 ms | 1.00 [0.45, 2.66] n=7 | 0.49 [0.01, 1.66] n=9 | 1.04 [0.96, 1.13] n=20 | 1.05 [0.47, 2.70] n=20 | 2.21 [0.78, 2.73] n=19 | 1.98 [0.80, 2.70] n=4 | 1.00 [0.96, 1.15] n=20 | 2.31 [0.79, 2.73] n=20 | 2.53 [0.81, 2.73] n=20 | 0.99 [0.96, 1.01] n=20 | 0.92 [0.49, 2.68] n=10 | 0.75 [0.75, 0.75] n=1 | 0.82 [0.75, 0.85] n=3 | 1.01 [0.96, 1.13] n=20 | 0.46 [0.36, 0.60] n=13 | 0.64 [0.39, 0.86] n=20 | 2.10 [1.00, 2.73] n=19 | 2.71 [2.69, 2.73] n=20 | 2.64 [2.33, 2.74] n=20 | 2.71 [2.51, 2.76] n=20 | 2.71 [2.66, 2.73] n=20 | 1.37 [0.72, 2.63] n=18 | 0.91 [0.61, 2.37] n=20 |
| lower_bound | 0.365 ms | 1.04 [1.00, 1.07] n=10 | 0.81 [0.01, 1.10] n=17 | 1.00 [1.00, 1.00] n=20 | 1.10 [1.00, 1.93] n=20 | 1.10 [0.14, 2.71] n=17 | 1.11 [1.03, 1.26] n=4 | 1.01 [1.00, 1.04] n=20 | 2.12 [1.06, 2.81] n=19 | 1.49 [0.99, 2.49] n=20 | 1.06 [1.00, 2.81] n=20 | 0.76 [0.01, 1.08] n=14 | 1.03 [1.02, 1.04] n=2 | 1.02 [1.02, 1.02] n=1 | 1.00 [1.00, 1.00] n=20 | 1.06 [1.03, 1.08] n=12 | 1.06 [1.03, 1.12] n=20 | 2.21 [1.02, 2.96] n=20 | 2.81 [2.75, 2.86] n=20 | 2.43 [1.52, 5.25] n=20 | 5.73 [2.58, 8.54] n=20 | 1.27 [1.02, 3.00] n=20 | 1.04 [1.01, 1.11] n=20 | 1.06 [1.03, 1.11] n=20 |
| mvt | 23.6 us | 0.83 [0.08, 1.69] n=14 | 0.77 [0.02, 1.79] n=13 | 1.15 [1.05, 1.36] n=20 | 2.78 [0.85, 7.06] n=20 | 4.20 [1.04, 7.58] n=17 | 2.59 [1.39, 4.55] n=4 | 1.24 [1.05, 1.37] n=20 | 5.40 [1.21, 8.30] n=12 | 6.81 [4.49, 10.39] n=20 | 1.22 [1.05, 1.37] n=20 | 1.20 [0.64, 4.03] n=11 | 0.94 [0.84, 1.00] n=10 | 0.84 [0.27, 1.76] n=6 | 1.08 [1.00, 1.23] n=20 | 0.91 [0.85, 0.95] n=16 | 0.96 [0.85, 1.51] n=20 | 3.17 [1.44, 9.92] n=20 | 7.51 [1.77, 9.01] n=20 | 8.85 [4.07, 10.40] n=20 | 9.54 [6.63, 10.43] n=20 | 3.74 [1.62, 8.32] n=20 | 2.89 [0.88, 6.04] n=20 | 3.38 [0.88, 5.01] n=20 |
| nrm2 | 14.9 us | 4.69 [2.00, 9.51] n=15 | 3.11 [1.00, 3.99] n=14 | 1.00 [1.00, 1.00] n=20 | 4.49 [3.89, 11.89] n=20 | 3.51 [1.00, 7.94] n=17 | 4.88 [2.00, 11.89] n=2 | 0.80 [0.50, 1.00] n=20 | 7.41 [3.90, 11.89] n=19 | 5.60 [1.00, 11.89] n=18 | 0.77 [0.60, 1.00] n=20 | 3.81 [1.00, 11.88] n=9 | 1.16 [1.00, 3.99] n=14 | 1.36 [0.43, 11.89] n=16 | 1.00 [1.00, 1.00] n=20 | 3.06 [0.04, 7.94] n=13 | 2.75 [0.04, 3.99] n=17 | 2.85 [1.00, 11.89] n=20 | 11.65 [7.94, 11.89] n=20 | 11.12 [9.51, 11.90] n=20 | 8.11 [1.00, 11.89] n=20 | 6.45 [3.99, 7.15] n=20 | 4.53 [2.41, 7.94] n=19 | 3.47 [1.00, 3.99] n=20 |
| popcount | 5.4 us | 0.55 [0.02, 2.87] n=14 | 0.49 [0.02, 1.62] n=16 | 0.69 [0.02, 1.20] n=20 | 0.93 [0.02, 2.86] n=20 | 2.17 [0.86, 3.22] n=17 | 2.35 [1.93, 3.19] n=3 | 0.74 [0.30, 1.20] n=20 | 2.07 [1.16, 3.20] n=12 | 2.06 [0.40, 3.39] n=20 | 0.73 [0.24, 1.20] n=20 | 0.77 [0.28, 2.09] n=17 | 0.72 [0.02, 2.10] n=11 | 0.71 [0.02, 1.43] n=8 | 0.15 [0.02, 1.00] n=20 | 0.34 [0.02, 1.44] n=15 | 0.25 [0.02, 1.44] n=12 | 1.91 [0.36, 3.38] n=20 | 3.03 [2.85, 3.39] n=20 | 2.96 [1.90, 3.40] n=20 | 3.20 [2.87, 3.48] n=20 | 0.46 [0.30, 2.87] n=18 | 1.37 [1.29, 1.44] n=20 | 0.87 [0.02, 3.37] n=20 |
| prefix_sum | 3.39 us | 0.85 [0.68, 0.99] n=14 | 0.79 [0.39, 0.99] n=12 | 1.00 [1.00, 1.00] n=20 | 0.41 [0.02, 0.99] n=20 | 0.53 [0.02, 1.00] n=9 | 0.71 [0.34, 1.00] n=4 | 1.02 [0.82, 1.26] n=20 | 0.84 [0.76, 1.15] n=18 | 0.80 [0.32, 1.22] n=20 | 1.00 [1.00, 1.00] n=20 | 0.88 [0.30, 1.23] n=14 | 0.77 [0.68, 1.18] n=15 | 0.73 [0.68, 1.00] n=18 | 1.00 [1.00, 1.00] n=20 | 0.90 [0.68, 0.99] n=19 | 0.93 [0.84, 1.00] n=20 | 1.12 [1.00, 1.26] n=20 | 1.09 [0.78, 1.18] n=20 | 0.61 [0.33, 1.24] n=20 | 1.06 [0.78, 1.39] n=20 | 1.12 [0.97, 1.16] n=20 | 0.93 [0.84, 1.00] n=20 | 0.89 [0.84, 1.00] n=20 |
| scal | 5.53 us | 3.14 [1.63, 3.79] n=13 | 2.64 [0.56, 3.82] n=15 | 1.00 [1.00, 1.00] n=20 | 2.78 [1.11, 3.79] n=19 | 2.98 [1.48, 3.79] n=18 | 3.29 [2.22, 3.79] n=4 | 1.00 [1.00, 1.00] n=20 | 3.34 [1.96, 3.80] n=14 | 3.52 [1.63, 3.79] n=20 | 1.07 [1.00, 3.75] n=20 | 2.39 [0.55, 3.60] n=11 | 1.04 [0.56, 3.80] n=15 | 0.98 [0.56, 3.16] n=8 | 1.00 [1.00, 1.00] n=20 | 3.25 [2.74, 3.60] n=16 | 2.83 [1.11, 3.81] n=19 | 3.13 [1.94, 3.71] n=20 | 3.67 [3.67, 3.69] n=20 | 3.68 [3.62, 3.77] n=20 | 3.67 [3.62, 3.70] n=20 | 2.15 [1.95, 3.67] n=20 | 3.63 [3.16, 3.80] n=20 | 3.44 [2.96, 3.79] n=20 |
| sort8 | 0.103 ms | 2.64 [1.10, 4.96] n=6 | 3.26 [1.04, 5.79] n=5 | 1.72 [1.00, 5.00] n=18 | 4.76 [1.07, 9.64] n=18 | 8.46 [4.06, 21.44] n=17 | 4.27 [1.09, 9.48] n=4 | 4.06 [1.00, 9.54] n=20 | 9.94 [5.93, 20.66] n=9 | 9.53 [9.10, 9.71] n=20 | 4.59 [0.56, 13.10] n=20 | 7.33 [1.59, 9.55] n=15 | 5.31 [4.68, 5.79] n=3 | 3.97 [2.66, 5.76] n=6 | 1.41 [1.00, 1.69] n=19 | 3.54 [1.02, 5.31] n=7 | 1.64 [0.76, 5.37] n=17 | 9.53 [9.40, 9.63] n=20 | 9.54 [9.41, 9.71] n=20 | 11.43 [6.62, 20.38] n=20 | 18.09 [9.10, 20.54] n=20 | 3.18 [1.56, 9.56] n=20 | 7.82 [5.42, 9.58] n=19 | 9.12 [7.27, 9.56] n=20 |
| spmv | 6.54 us | 0.53 [0.04, 0.91] n=14 | 0.66 [0.38, 0.92] n=18 | 0.92 [0.88, 0.92] n=20 | 0.52 [0.02, 1.05] n=20 | 0.73 [0.56, 0.93] n=18 | 0.75 [0.62, 0.88] n=4 | 0.90 [0.81, 0.92] n=20 | 0.74 [0.49, 1.05] n=19 | 0.77 [0.64, 0.91] n=19 | 0.91 [0.87, 0.92] n=20 | 0.64 [0.56, 0.80] n=11 | 0.65 [0.37, 0.98] n=9 | 0.27 [0.04, 0.73] n=3 | 0.90 [0.88, 0.92] n=20 | 0.64 [0.37, 0.75] n=11 | 0.68 [0.59, 0.78] n=19 | 0.71 [0.60, 0.82] n=20 | 0.75 [0.56, 0.99] n=20 | 0.75 [0.58, 0.99] n=20 | 0.69 [0.59, 0.90] n=20 | 0.68 [0.57, 0.82] n=20 | 0.44 [0.04, 0.95] n=20 | 0.69 [0.58, 0.86] n=20 |
| syrk | 0.193 ms | 0.61 [0.37, 1.91] n=10 | 0.49 [0.37, 0.63] n=8 | 0.82 [0.77, 1.14] n=20 | 0.68 [0.20, 3.18] n=18 | 1.92 [0.48, 3.85] n=14 | 1.48 [0.41, 2.87] n=4 | 0.93 [0.71, 3.18] n=19 | 3.66 [0.90, 5.52] n=12 | 2.73 [0.74, 6.29] n=20 | 0.94 [0.77, 3.19] n=20 | 0.65 [0.22, 2.67] n=6 | 0.50 [0.39, 0.60] n=3 | 0.71 [0.69, 0.75] n=3 | 0.81 [0.67, 1.15] n=20 | 0.52 [0.17, 1.07] n=14 | 0.56 [0.38, 1.43] n=18 | 1.34 [0.68, 3.37] n=20 | 2.09 [0.69, 4.46] n=20 | 4.14 [1.55, 6.79] n=18 | 5.14 [2.50, 7.14] n=20 | 1.13 [0.70, 3.23] n=20 | 0.87 [0.02, 2.92] n=19 | 1.74 [0.37, 2.93] n=20 |
| trmm | 0.419 ms | 0.56 [0.04, 0.86] n=9 | 0.61 [0.04, 1.42] n=10 | 1.06 [1.03, 1.11] n=17 | 2.03 [0.04, 5.93] n=18 | 3.90 [0.84, 8.86] n=16 | 0.42 [0.04, 4.53] n=2 | 2.25 [1.06, 8.91] n=19 | 8.37 [4.88, 12.80] n=12 | 5.32 [3.32, 9.42] n=20 | 2.13 [1.06, 2.21] n=20 | 1.53 [0.04, 6.36] n=8 | 0.42 [0.04, 0.86] n=5 | 0.69 [0.58, 0.86] n=4 | 1.04 [0.98, 1.07] n=20 | 0.79 [0.76, 0.86] n=9 | 0.49 [0.02, 1.58] n=18 | 3.50 [1.57, 7.54] n=20 | 4.86 [4.65, 6.26] n=20 | 6.82 [2.90, 9.37] n=20 | 8.94 [6.30, 12.34] n=20 | 3.27 [1.01, 6.92] n=18 | 1.99 [0.04, 4.81] n=20 | 3.96 [0.82, 7.09] n=20 |
| trmv | 9.08 us | 0.84 [0.20, 2.37] n=16 | 0.81 [0.27, 1.03] n=17 | 1.05 [1.05, 1.05] n=20 | 1.52 [0.37, 4.08] n=20 | 3.35 [0.43, 5.57] n=15 | 3.74 [3.53, 4.07] n=4 | 1.04 [1.04, 1.05] n=20 | 5.14 [3.87, 6.10] n=18 | 3.91 [0.97, 6.82] n=20 | 1.39 [1.04, 4.43] n=20 | 0.59 [0.36, 0.98] n=6 | 0.92 [0.76, 1.03] n=11 | 0.82 [0.29, 1.02] n=9 | 1.05 [1.04, 1.05] n=20 | 0.95 [0.83, 1.51] n=19 | 0.97 [0.82, 1.03] n=19 | 2.66 [1.04, 5.48] n=20 | 5.70 [4.03, 6.20] n=20 | 5.86 [5.10, 6.60] n=20 | 5.95 [5.47, 6.29] n=20 | 3.87 [2.41, 5.38] n=20 | 2.42 [0.56, 3.84] n=19 | 2.56 [0.67, 3.97] n=20 |

**large**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_full) | DeepSeek-V4-Flash (desc_thinking) | DeepSeek-V4-Flash (desc_viac) | DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | GLM-5.3-Flash (desc_full) | GLM-5.3-Flash (desc_thinking) | GLM-5.3-Flash (desc_viac) | GLM-5.3-Flash@reasoning-none (desc_thinking) | Kimi-K3 (desc_full) | Kimi-K3 (desc_viac) | Qwen3.8-27B@reasoning-low (desc_thinking) | Qwen3.8-27B@reasoning-none (desc_full) | Qwen3.8-27B@reasoning-none (desc_thinking) | Qwen3.8-27B@reasoning-none (desc_viac) | claude-haiku-4-5-20251001@thinking-off (desc_claude) | claude-haiku-4-5-20251001@thinking-on (desc_claude) | claude-haiku-5-5@thinking-on (desc_claude) | claude-opus-5-5@thinking-on (desc_claude) | claude-opus-5@thinking-off (desc_claude) | claude-opus-5@thinking-on (desc_claude) | claude-sonnet-5-5@thinking-on (desc_claude) | claude-sonnet-5@thinking-off (desc_claude) | claude-sonnet-5@thinking-on (desc_claude) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | 0.60 [0.28, 0.98] n=6 | 0.98 [0.87, 1.16] n=8 | 1.03 [1.02, 1.04] n=19 | 1.58 [0.41, 3.84] n=17 | 4.70 [2.30, 5.94] n=15 | 2.22 [1.01, 5.37] n=4 | 2.58 [1.43, 2.73] n=20 | 5.45 [3.84, 7.44] n=18 | 5.34 [3.81, 6.44] n=20 | 2.03 [1.01, 2.73] n=20 | 0.97 [0.77, 1.02] n=8 | 0.94 [0.92, 0.97] n=2 | - | 1.02 [1.01, 1.03] n=20 | 0.87 [0.46, 0.97] n=7 | 0.85 [0.28, 0.98] n=16 | 1.53 [0.97, 3.48] n=20 | 5.75 [5.29, 6.09] n=20 | 6.15 [5.34, 8.21] n=20 | 7.25 [6.04, 13.25] n=20 | 1.07 [1.01, 1.89] n=20 | 2.08 [0.97, 5.49] n=19 | 0.95 [0.36, 5.44] n=20 |
| 3mm | 1.12e+03 ms | 0.73 [0.57, 0.92] n=2 | 0.95 [0.92, 1.01] n=3 | 1.03 [1.03, 1.03] n=20 | 1.54 [0.78, 5.58] n=18 | 4.86 [2.00, 7.33] n=18 | 5.75 [5.36, 6.09] n=3 | 2.59 [1.88, 2.75] n=20 | 6.26 [3.86, 14.96] n=13 | 5.39 [3.84, 7.64] n=20 | 3.12 [2.34, 9.44] n=20 | 1.16 [0.68, 3.34] n=6 | - | - | 1.02 [1.00, 1.03] n=20 | 0.80 [0.28, 0.95] n=12 | 0.89 [0.28, 0.99] n=19 | 1.27 [0.98, 4.33] n=20 | 5.94 [5.42, 6.65] n=20 | 7.64 [5.93, 13.51] n=20 | 10.88 [6.36, 16.65] n=20 | 3.03 [1.01, 6.15] n=20 | 1.17 [0.40, 5.37] n=17 | 0.84 [0.38, 1.80] n=20 |
| atax | 23.9 ms | 0.73 [0.34, 1.07] n=12 | 0.89 [0.50, 2.42] n=7 | 0.79 [0.60, 1.11] n=20 | 1.70 [0.86, 2.43] n=20 | 1.80 [1.19, 2.42] n=14 | 1.85 [1.53, 2.45] n=3 | 0.92 [0.60, 1.11] n=20 | 1.93 [1.33, 2.53] n=15 | 2.08 [1.34, 2.58] n=19 | 0.99 [0.86, 1.11] n=20 | 0.68 [0.04, 2.19] n=7 | 0.74 [0.55, 0.95] n=10 | 0.58 [0.37, 0.95] n=6 | 0.76 [0.60, 1.12] n=20 | 0.69 [0.56, 0.94] n=14 | 0.67 [0.37, 0.95] n=19 | 1.41 [1.07, 2.44] n=20 | 2.46 [2.37, 2.57] n=20 | 2.15 [1.66, 2.56] n=20 | 2.50 [1.79, 3.30] n=20 | 2.02 [1.28, 2.47] n=20 | 2.20 [1.66, 2.46] n=20 | 1.49 [0.85, 2.45] n=20 |
| axpy | 13 ms | 1.12 [0.97, 1.18] n=15 | 1.14 [1.12, 1.15] n=16 | 1.00 [1.00, 1.00] n=20 | 1.14 [1.11, 1.16] n=19 | 1.15 [1.12, 1.19] n=20 | 1.14 [1.13, 1.15] n=4 | 1.01 [1.00, 1.13] n=20 | 1.14 [1.12, 1.20] n=15 | 1.12 [0.97, 1.15] n=20 | 1.02 [1.00, 1.07] n=20 | 1.14 [1.12, 1.17] n=12 | 1.07 [0.95, 1.18] n=9 | 1.06 [0.94, 1.17] n=9 | 1.00 [1.00, 1.00] n=20 | 1.14 [0.99, 1.18] n=15 | 1.13 [1.00, 1.17] n=20 | 1.14 [1.12, 1.18] n=20 | 1.13 [1.12, 1.14] n=20 | 1.12 [1.11, 1.14] n=20 | 1.12 [1.11, 1.14] n=20 | 1.14 [1.12, 1.18] n=20 | 1.13 [1.11, 1.21] n=20 | 1.13 [1.12, 1.15] n=20 |
| bicg | 64.6 ms | 1.39 [0.04, 6.90] n=12 | 1.54 [1.17, 2.55] n=7 | 1.67 [1.00, 3.00] n=20 | 6.88 [4.17, 8.15] n=20 | 6.55 [2.88, 8.11] n=17 | 7.87 [7.87, 7.87] n=1 | 2.20 [1.01, 3.00] n=20 | 6.67 [2.53, 8.22] n=19 | 7.54 [4.49, 8.43] n=20 | 2.35 [1.01, 8.46] n=20 | 5.93 [3.53, 7.15] n=7 | 2.30 [1.18, 4.05] n=4 | 4.15 [4.12, 4.20] n=3 | 1.61 [1.00, 2.75] n=20 | 1.96 [1.17, 3.94] n=15 | 1.50 [0.13, 3.69] n=19 | 5.20 [2.61, 8.21] n=20 | 7.87 [4.21, 8.26] n=20 | 7.92 [7.21, 8.24] n=20 | 8.12 [7.28, 12.64] n=20 | 5.86 [4.16, 8.24] n=20 | 7.37 [6.07, 8.18] n=20 | 5.79 [2.83, 8.03] n=20 |
| dot | 16.6 ms | 1.37 [0.96, 1.49] n=11 | 1.47 [1.44, 1.51] n=8 | 1.01 [1.01, 1.01] n=20 | 1.43 [0.98, 1.50] n=19 | 1.26 [0.97, 1.52] n=16 | 1.21 [1.00, 1.50] n=4 | 1.10 [1.01, 1.48] n=20 | 1.36 [1.00, 1.50] n=20 | 1.31 [0.97, 1.47] n=19 | 1.04 [1.01, 1.45] n=20 | 1.38 [1.00, 1.49] n=11 | 1.19 [0.96, 1.56] n=10 | 1.08 [0.97, 1.48] n=12 | 1.01 [1.01, 1.01] n=20 | 1.42 [0.99, 1.57] n=11 | 1.48 [1.43, 1.51] n=17 | 1.19 [0.99, 1.58] n=20 | 1.35 [0.98, 1.39] n=20 | 1.38 [1.37, 1.39] n=20 | 1.38 [1.36, 1.39] n=20 | 1.45 [1.35, 1.59] n=20 | 1.44 [1.36, 1.50] n=20 | 1.46 [1.44, 1.52] n=20 |
| gemm | 482 ms | 0.85 [0.41, 2.78] n=13 | 0.89 [0.31, 2.74] n=13 | 0.89 [0.52, 1.39] n=20 | 1.93 [1.30, 2.80] n=19 | 2.21 [0.52, 3.20] n=17 | 2.78 [2.42, 3.22] n=4 | 1.26 [0.75, 1.42] n=20 | 3.51 [1.96, 4.87] n=17 | 3.11 [1.96, 5.53] n=20 | 1.30 [0.52, 1.52] n=20 | 1.57 [0.52, 2.77] n=11 | 0.50 [0.36, 0.76] n=5 | 0.52 [0.39, 0.91] n=6 | 0.81 [0.52, 1.25] n=20 | 0.45 [0.22, 0.51] n=10 | 0.58 [0.39, 1.46] n=13 | 1.58 [0.76, 3.05] n=20 | 3.18 [2.80, 3.40] n=20 | 3.46 [2.81, 4.04] n=20 | 4.34 [3.02, 9.16] n=20 | 2.45 [0.52, 3.31] n=20 | 2.25 [1.23, 2.82] n=19 | 2.50 [0.76, 3.06] n=20 |
| gemver | 61.6 ms | 0.96 [0.92, 0.99] n=3 | 1.04 [0.99, 1.10] n=5 | 1.07 [1.00, 1.10] n=20 | 1.66 [0.64, 2.60] n=17 | 2.24 [1.04, 2.70] n=18 | 2.21 [1.60, 2.87] n=4 | 1.29 [1.09, 1.59] n=20 | 2.15 [1.66, 2.66] n=13 | 2.62 [1.86, 3.71] n=20 | 1.23 [1.00, 1.58] n=20 | 0.44 [0.12, 2.52] n=4 | 0.96 [0.96, 0.96] n=1 | 0.91 [0.91, 0.91] n=1 | 1.06 [1.00, 1.10] n=20 | 0.84 [0.69, 1.00] n=12 | 0.78 [0.62, 1.01] n=18 | 1.90 [1.01, 2.70] n=20 | 2.67 [1.92, 3.71] n=20 | 2.63 [1.74, 2.85] n=19 | 3.05 [2.37, 3.80] n=20 | 1.29 [1.01, 1.88] n=20 | 1.95 [0.99, 2.69] n=19 | 1.69 [0.95, 2.69] n=20 |
| gesummv | 36.6 ms | 4.55 [3.72, 6.23] n=5 | 1.32 [0.04, 6.33] n=6 | 2.23 [2.02, 2.47] n=20 | 5.78 [3.87, 6.38] n=17 | 5.21 [3.80, 6.27] n=12 | 5.33 [3.95, 6.23] n=3 | 2.28 [2.02, 2.47] n=20 | 5.53 [3.79, 6.35] n=18 | 6.01 [3.99, 6.30] n=20 | 2.56 [2.45, 5.32] n=20 | 3.89 [2.01, 5.58] n=8 | 3.83 [3.83, 3.83] n=1 | 3.20 [1.18, 5.40] n=7 | 2.14 [1.00, 2.45] n=20 | 2.21 [1.51, 3.91] n=13 | 3.27 [1.51, 4.05] n=17 | 4.70 [3.89, 6.18] n=20 | 5.81 [5.69, 5.92] n=20 | 5.91 [5.73, 6.09] n=20 | 5.85 [5.68, 6.08] n=20 | 5.00 [3.84, 6.18] n=20 | 5.54 [3.88, 6.25] n=20 | 4.07 [3.79, 6.37] n=20 |
| heat3d | 103 ms | 0.61 [0.55, 0.71] n=3 | 0.44 [0.25, 0.60] n=7 | 1.00 [0.82, 1.18] n=20 | 0.56 [0.22, 0.91] n=20 | 1.77 [0.86, 2.04] n=17 | 1.94 [1.90, 1.98] n=4 | 1.03 [0.89, 1.17] n=19 | 1.78 [0.91, 2.02] n=12 | 1.90 [1.20, 2.02] n=20 | 1.01 [0.91, 1.16] n=20 | 1.09 [0.73, 1.95] n=7 | 0.67 [0.67, 0.67] n=1 | 0.65 [0.65, 0.65] n=1 | 0.94 [0.88, 1.08] n=20 | 0.34 [0.24, 0.61] n=8 | 0.55 [0.25, 0.74] n=18 | 1.19 [0.72, 1.97] n=20 | 1.94 [1.91, 1.95] n=20 | 1.93 [1.86, 2.03] n=20 | 1.95 [1.88, 2.02] n=20 | 1.66 [0.82, 2.04] n=20 | 1.19 [0.51, 1.91] n=18 | 1.09 [0.41, 1.97] n=20 |
| histogram | 27.1 ms | 1.01 [0.66, 1.11] n=15 | 1.01 [0.94, 1.09] n=16 | 0.99 [0.99, 0.99] n=20 | 1.07 [0.95, 1.13] n=20 | 1.03 [0.97, 1.11] n=20 | 1.03 [0.99, 1.09] n=4 | 1.00 [0.99, 1.02] n=20 | 1.09 [0.97, 1.13] n=20 | 1.06 [0.96, 1.13] n=20 | 1.04 [0.99, 1.14] n=20 | 0.98 [0.15, 1.13] n=20 | 0.61 [0.15, 1.00] n=12 | 0.72 [0.15, 1.12] n=12 | 0.99 [0.99, 1.00] n=20 | 1.03 [0.97, 1.08] n=18 | 1.06 [0.96, 1.10] n=20 | 1.05 [0.95, 1.12] n=20 | 1.09 [1.02, 1.13] n=20 | 1.11 [1.04, 1.13] n=20 | 1.13 [1.12, 1.13] n=20 | 1.06 [0.94, 1.13] n=20 | 1.05 [0.82, 1.10] n=20 | 1.06 [0.97, 1.10] n=20 |
| jacobi1d | 108 ms | 1.64 [0.98, 2.40] n=10 | 1.48 [0.98, 2.41] n=12 | 0.99 [0.99, 1.00] n=20 | 2.30 [1.86, 2.42] n=20 | 2.29 [1.00, 2.42] n=18 | 2.40 [2.38, 2.42] n=4 | 1.07 [0.99, 2.01] n=20 | 2.38 [1.92, 2.43] n=20 | 2.38 [1.89, 2.43] n=20 | 1.03 [0.99, 2.01] n=20 | 2.35 [2.00, 2.42] n=9 | 1.32 [0.99, 1.94] n=9 | 1.30 [0.98, 1.84] n=6 | 0.99 [0.99, 0.99] n=18 | 1.07 [0.98, 1.61] n=16 | 1.46 [0.99, 2.01] n=20 | 1.97 [0.99, 2.41] n=20 | 2.40 [2.37, 2.42] n=20 | 2.39 [2.35, 2.41] n=20 | 2.38 [2.33, 2.42] n=20 | 2.40 [2.37, 2.41] n=20 | 2.33 [1.94, 2.40] n=20 | 2.00 [0.99, 2.40] n=20 |
| jacobi2d | 64.5 ms | 0.85 [0.47, 1.43] n=7 | 0.47 [0.01, 1.20] n=9 | 1.03 [1.00, 1.08] n=20 | 1.15 [0.50, 1.43] n=20 | 1.39 [0.95, 1.48] n=19 | 1.43 [1.38, 1.47] n=4 | 1.01 [1.00, 1.09] n=20 | 1.41 [1.25, 1.48] n=20 | 1.45 [1.40, 1.49] n=20 | 1.00 [1.00, 1.01] n=20 | 1.19 [0.67, 1.42] n=10 | 0.76 [0.76, 0.76] n=1 | 0.83 [0.76, 0.87] n=3 | 1.01 [1.00, 1.08] n=20 | 0.47 [0.38, 0.61] n=13 | 0.65 [0.41, 0.88] n=20 | 1.33 [1.00, 1.48] n=19 | 1.48 [1.46, 1.49] n=20 | 1.44 [1.39, 1.49] n=20 | 1.46 [1.42, 1.49] n=20 | 1.47 [1.43, 1.48] n=20 | 1.25 [0.82, 1.43] n=18 | 0.94 [0.61, 1.39] n=20 |
| lower_bound | 106 ms | 0.93 [0.86, 1.09] n=10 | 0.92 [0.79, 0.99] n=16 | 1.03 [1.02, 1.04] n=20 | 0.93 [0.82, 1.01] n=20 | 0.92 [0.71, 1.78] n=17 | 0.85 [0.76, 0.91] n=4 | 1.03 [1.02, 1.04] n=20 | 0.92 [0.81, 1.84] n=19 | 1.03 [0.76, 1.89] n=20 | 1.03 [1.02, 1.14] n=20 | 0.92 [0.84, 1.00] n=13 | 0.96 [0.96, 0.96] n=2 | 0.95 [0.95, 0.95] n=1 | 1.03 [1.02, 1.04] n=20 | 0.90 [0.87, 0.99] n=12 | 0.91 [0.82, 1.00] n=20 | 0.98 [0.80, 1.14] n=20 | 1.11 [1.00, 1.14] n=20 | 0.99 [0.75, 2.32] n=20 | 2.42 [1.90, 3.35] n=20 | 0.94 [0.85, 1.15] n=20 | 0.93 [0.84, 0.99] n=20 | 0.90 [0.84, 0.99] n=20 |
| mvt | 43.8 ms | 0.85 [0.08, 1.17] n=14 | 0.75 [0.02, 1.19] n=13 | 1.10 [1.01, 1.57] n=20 | 3.38 [1.09, 5.43] n=20 | 2.39 [1.01, 3.20] n=17 | 2.34 [1.82, 3.03] n=4 | 1.30 [1.00, 1.57] n=20 | 2.87 [1.02, 4.58] n=12 | 3.98 [1.96, 5.55] n=20 | 1.40 [1.01, 2.02] n=20 | 1.88 [1.00, 5.08] n=11 | 0.93 [0.78, 1.00] n=10 | 0.81 [0.37, 1.12] n=6 | 1.04 [1.00, 1.15] n=20 | 0.94 [0.85, 0.98] n=16 | 1.04 [0.87, 1.77] n=20 | 2.76 [1.63, 5.52] n=20 | 4.72 [1.19, 5.58] n=20 | 4.94 [3.05, 5.66] n=20 | 4.45 [2.28, 5.24] n=20 | 2.80 [1.44, 5.49] n=20 | 2.30 [1.01, 5.12] n=20 | 2.77 [1.01, 4.44] n=20 |
| nrm2 | 31.7 ms | 2.16 [1.72, 2.44] n=15 | 1.92 [0.97, 2.22] n=14 | 1.00 [1.00, 1.00] n=20 | 2.22 [1.96, 2.43] n=20 | 1.94 [0.97, 2.44] n=17 | 1.96 [1.61, 2.37] n=2 | 0.76 [0.41, 1.00] n=20 | 2.23 [1.19, 2.44] n=20 | 2.02 [1.00, 2.45] n=18 | 0.77 [0.59, 1.00] n=20 | 1.89 [1.00, 2.43] n=9 | 1.08 [0.95, 1.96] n=14 | 1.07 [0.41, 2.38] n=16 | 1.00 [1.00, 1.00] n=20 | 1.52 [0.02, 2.44] n=13 | 1.55 [0.03, 2.21] n=17 | 1.42 [0.95, 2.29] n=20 | 2.30 [2.28, 2.43] n=20 | 2.18 [1.92, 2.37] n=20 | 2.02 [1.00, 2.36] n=20 | 1.97 [1.93, 1.98] n=20 | 2.22 [1.94, 2.44] n=19 | 2.01 [0.96, 2.22] n=20 |
| popcount | 13.6 ms | 0.47 [0.03, 1.19] n=14 | 0.46 [0.03, 1.10] n=16 | 0.69 [0.02, 1.04] n=20 | 0.79 [0.03, 1.19] n=20 | 1.14 [0.88, 1.20] n=17 | 1.17 [1.14, 1.20] n=3 | 0.71 [0.35, 1.04] n=20 | 1.13 [1.04, 1.20] n=12 | 1.01 [0.45, 1.20] n=20 | 0.71 [0.29, 1.04] n=20 | 0.73 [0.34, 1.14] n=17 | 0.68 [0.03, 1.13] n=11 | 0.67 [0.03, 1.09] n=8 | 0.16 [0.02, 1.00] n=20 | 0.32 [0.03, 1.08] n=15 | 0.23 [0.03, 1.08] n=12 | 1.00 [0.42, 1.20] n=20 | 1.18 [1.14, 1.20] n=20 | 1.18 [1.13, 1.21] n=20 | 1.19 [1.14, 1.21] n=20 | 0.50 [0.35, 1.20] n=18 | 1.07 [1.06, 1.08] n=20 | 0.66 [0.03, 1.18] n=20 |
| prefix_sum | 12.4 ms | 0.98 [0.94, 1.00] n=14 | 0.94 [0.65, 0.99] n=12 | 1.00 [0.99, 1.00] n=20 | 0.59 [0.02, 0.99] n=20 | 0.64 [0.02, 1.02] n=9 | 0.86 [0.58, 1.01] n=4 | 0.97 [0.50, 1.03] n=20 | 1.01 [0.99, 1.06] n=18 | 0.98 [0.54, 1.04] n=20 | 1.00 [1.00, 1.00] n=20 | 0.94 [0.50, 1.03] n=14 | 0.96 [0.92, 1.02] n=15 | 0.95 [0.92, 1.00] n=18 | 1.00 [0.99, 1.00] n=20 | 0.98 [0.95, 1.00] n=19 | 0.99 [0.97, 1.00] n=20 | 1.02 [0.99, 1.05] n=20 | 1.02 [1.01, 1.03] n=20 | 0.82 [0.56, 1.03] n=20 | 1.02 [0.98, 1.06] n=20 | 1.01 [1.00, 1.02] n=20 | 0.99 [0.98, 1.00] n=20 | 0.99 [0.98, 1.00] n=20 |
| scal | 21.9 ms | 1.41 [1.23, 1.45] n=13 | 1.34 [0.88, 1.51] n=15 | 0.99 [0.99, 0.99] n=20 | 1.37 [1.08, 1.46] n=19 | 1.42 [1.29, 1.52] n=18 | 1.43 [1.38, 1.52] n=4 | 0.99 [0.99, 0.99] n=20 | 1.44 [1.30, 1.52] n=14 | 1.44 [1.22, 1.52] n=20 | 1.01 [0.99, 1.41] n=20 | 1.30 [0.89, 1.45] n=11 | 1.06 [0.88, 1.45] n=15 | 1.02 [0.88, 1.41] n=8 | 0.99 [0.99, 0.99] n=20 | 1.41 [1.35, 1.46] n=16 | 1.36 [1.06, 1.45] n=19 | 1.45 [1.30, 1.53] n=20 | 1.46 [1.45, 1.47] n=20 | 1.47 [1.45, 1.48] n=20 | 1.47 [1.45, 1.50] n=20 | 1.33 [1.29, 1.48] n=20 | 1.43 [1.40, 1.52] n=20 | 1.41 [1.40, 1.45] n=20 |
| sort8 | 222 ms | 1.56 [1.11, 1.91] n=6 | 1.68 [1.04, 1.94] n=5 | 1.49 [1.00, 1.97] n=18 | 4.28 [1.06, 9.74] n=18 | 8.44 [4.15, 18.88] n=17 | 4.29 [1.08, 9.58] n=4 | 2.50 [1.00, 9.71] n=20 | 9.83 [6.03, 18.98] n=9 | 9.64 [9.19, 9.88] n=20 | 3.26 [0.57, 13.14] n=20 | 7.06 [1.55, 9.67] n=15 | 2.80 [1.90, 5.88] n=3 | 2.26 [1.66, 5.83] n=6 | 1.41 [1.00, 1.71] n=19 | 1.70 [1.03, 1.95] n=7 | 1.40 [0.93, 4.08] n=17 | 9.68 [9.47, 9.78] n=20 | 9.70 [9.55, 9.87] n=20 | 11.22 [6.65, 19.09] n=20 | 16.96 [9.18, 18.94] n=20 | 3.15 [1.55, 9.72] n=20 | 5.60 [1.87, 9.79] n=19 | 9.24 [7.19, 9.76] n=20 |
| spmv | 49.6 ms | 0.81 [0.17, 0.99] n=14 | 0.89 [0.81, 0.97] n=18 | 1.00 [1.00, 1.00] n=20 | 0.74 [0.12, 1.01] n=20 | 0.90 [0.72, 1.00] n=18 | 0.93 [0.89, 0.96] n=4 | 0.99 [0.82, 1.00] n=20 | 0.90 [0.67, 1.03] n=19 | 0.96 [0.72, 1.08] n=19 | 1.00 [1.00, 1.00] n=20 | 0.93 [0.89, 0.99] n=11 | 0.93 [0.88, 1.00] n=9 | 0.50 [0.16, 0.90] n=3 | 1.00 [1.00, 1.00] n=20 | 0.89 [0.88, 0.92] n=11 | 0.91 [0.70, 1.00] n=19 | 0.98 [0.88, 1.08] n=20 | 0.95 [0.77, 1.08] n=20 | 0.84 [0.72, 1.07] n=20 | 0.79 [0.71, 1.07] n=20 | 0.95 [0.82, 1.09] n=20 | 0.71 [0.15, 1.00] n=20 | 0.92 [0.88, 1.02] n=20 |
| syrk | 503 ms | 0.93 [0.70, 2.66] n=10 | 0.74 [0.45, 2.06] n=8 | 0.82 [0.76, 1.03] n=20 | 1.74 [0.58, 3.12] n=18 | 2.26 [0.46, 5.50] n=14 | 2.33 [1.06, 3.06] n=4 | 0.91 [0.76, 3.11] n=19 | 4.48 [0.77, 5.94] n=12 | 3.11 [0.75, 6.02] n=20 | 0.96 [0.76, 3.11] n=20 | 1.70 [0.75, 3.00] n=6 | 0.64 [0.49, 0.75] n=3 | 0.75 [0.75, 0.76] n=3 | 0.79 [0.76, 1.03] n=20 | 0.72 [0.53, 1.44] n=14 | 0.75 [0.46, 2.09] n=18 | 1.55 [0.75, 5.35] n=20 | 2.24 [0.75, 5.62] n=20 | 4.88 [1.07, 6.24] n=18 | 5.87 [3.45, 10.83] n=20 | 1.19 [0.75, 3.15] n=20 | 1.49 [0.03, 3.10] n=19 | 2.38 [0.71, 3.09] n=20 |
| trmm | 1.13e+03 ms | 1.16 [0.92, 4.76] n=8 | 1.04 [0.92, 2.25] n=9 | 1.05 [1.00, 1.30] n=17 | 3.99 [0.93, 7.55] n=16 | 4.31 [1.42, 7.76] n=16 | 6.70 [6.70, 6.70] n=1 | 3.11 [1.00, 12.61] n=19 | 8.40 [7.44, 11.96] n=12 | 5.22 [3.69, 8.19] n=20 | 3.16 [1.00, 3.36] n=20 | 3.79 [0.99, 7.58] n=7 | 0.99 [0.82, 1.28] n=4 | 0.88 [0.78, 0.99] n=4 | 1.00 [1.00, 1.01] n=20 | 0.97 [0.93, 0.99] n=9 | 1.12 [0.95, 3.78] n=15 | 4.18 [1.87, 7.69] n=20 | 6.91 [6.58, 7.95] n=20 | 7.01 [3.09, 10.55] n=20 | 8.13 [5.66, 16.46] n=20 | 3.44 [1.00, 7.81] n=18 | 4.07 [0.99, 6.66] n=19 | 6.23 [2.93, 7.92] n=20 |
| trmv | 8.71 ms | 0.95 [0.26, 1.79] n=16 | 0.99 [0.31, 1.88] n=17 | 0.98 [0.98, 0.98] n=20 | 1.83 [1.02, 2.14] n=20 | 2.11 [1.79, 2.34] n=15 | 2.04 [1.96, 2.12] n=4 | 1.00 [0.98, 1.02] n=20 | 2.22 [2.06, 2.33] n=18 | 2.02 [0.96, 3.26] n=20 | 1.15 [0.98, 2.17] n=20 | 1.66 [1.02, 1.89] n=6 | 1.00 [0.95, 1.02] n=11 | 0.88 [0.31, 1.02] n=9 | 0.98 [0.98, 1.02] n=20 | 1.00 [0.97, 1.42] n=19 | 1.00 [0.97, 1.02] n=19 | 1.64 [1.01, 2.32] n=20 | 2.32 [2.12, 2.36] n=20 | 2.24 [2.12, 2.35] n=20 | 2.28 [2.19, 2.33] n=20 | 2.06 [1.63, 2.36] n=20 | 1.97 [1.82, 2.12] n=19 | 2.01 [1.49, 2.12] n=20 |

