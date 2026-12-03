## Setup

| host | core | NUMA node | CPU | microcode | kernel | gcc | clang | THP | boost | governor |
|---|---|---|---|---|---|---|---|---|---|---|
| supercomp01a.r-ccs27.riken.jp | 20 | 1 | AMD EPYC 7302 16-Core Processor | 0x830107c | 6.12.0-264.16.1.el10_3.x86_64 | gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5) | clang version 21.1.8 (RESF 21.1.8-1.el10) | [always] madvise never | 1 | performance |

|  |  |
|---|---|
| sessions | 3 |
| timing processes | 4001 |
| answer measurements (final) | 2052 |
| measurements repeated because a neighbour core was busy | 9 |
| accepted although contended after 5 tries | 4 |
| metric | med over the samples of one process |
| gcc-O2-v3 repeated during the run: median / max deviation from its median | 0.16% / 437.01% (522 measurements) |
| re-measured from earlier sessions | 51 |

## Baselines: time of gcc-O2-v3 and speedup of the others over it

**small**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.28x |
| 3mm | 0.703 ms | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |
| atax | 20.9 us | scalar | 0.99x | 1.40x | 1.40x | 0.92x | 1.00x |
| axpy | 3.26 us | scalar | 1.02x | 2.06x | 2.06x | 2.07x | 1.00x |
| bicg | 52 us | scalar | 1.18x | 1.00x | 1.00x | 1.01x | 1.00x |
| cg | 0.553 ms | scalar | 1.02x | 1.25x | 1.81x | 1.16x | 0.99x |
| cholesky | 95.6 us | scalar | 1.00x | 1.31x | 3.38x | 0.59x | 1.00x |
| dot | 7.44 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| fft | 75 us | vectorised | 0.90x | 1.18x | 0.84x | 1.08x | 0.91x |
| gemm | 0.479 ms | scalar | 0.82x | 4.69x | 4.69x | 4.40x | 0.99x |
| gemver | 37.8 us | scalar | 0.99x | 1.42x | 1.40x | 0.93x | 0.38x |
| gesummv | 29.9 us | scalar | 0.95x | 1.00x | 1.00x | 1.00x | 0.96x |
| heat3d | 0.342 ms | scalar | 0.83x | 2.14x | 2.14x | 2.23x | 0.85x |
| histogram | 7.23 us | scalar | 1.00x | 1.00x | 1.00x | 0.22x | 0.99x |
| jacobi1d | 0.501 ms | scalar | 1.00x | 4.04x | 6.66x | 4.03x | 1.00x |
| jacobi2d | 0.264 ms | scalar | 0.99x | 2.60x | 2.59x | 2.41x | 0.98x |
| lower_bound | 0.365 ms | scalar | 1.00x | 1.00x | 1.00x | 1.04x | 0.97x |
| lu | 0.165 ms | vectorised | 0.98x | 2.57x | 2.58x | 0.91x | 0.88x |
| mvt | 23.6 us | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 1.00x |
| ni_faceflux | 0.889 ms | vectorised | 0.77x | 1.87x | 2.52x | 2.29x | 0.88x |
| ni_flattening | 15.7 us | vectorised | 0.98x | 0.87x | 2.16x | 1.89x | 1.00x |
| nrm2 | 14.9 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| popcount | 5.4 us | scalar | 0.02x | 1.11x | 1.11x | 3.23x | 0.02x |
| prefix_sum | 3.4 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.81x |
| scal | 5.61 us | scalar | 0.98x | 3.77x | 3.77x | 3.72x | 1.00x |
| sort8 | 0.103 ms | scalar | 1.00x | 1.00x | 1.00x | 5.91x | 1.05x |
| spark_cfldt | 17.8 us | vectorised | 0.88x | 1.00x | 1.00x | 1.00x | 0.98x |
| spark_faceflux | 0.791 ms | vectorised | 0.74x | 1.88x | 2.21x | 2.21x | 0.89x |
| spark_flattening | 50.6 us | vectorised | 0.86x | 1.04x | 2.63x | 2.31x | 1.03x |
| spark_riemann | 0.102 ms | scalar | 0.95x | 1.07x | 1.18x | 1.26x | 0.97x |
| spark_rkupdate | 47.1 us | scalar | 0.93x | 1.49x | 1.53x | 1.80x | 1.06x |
| spark_shockdetect | 53.1 us | vectorised | 1.00x | 1.00x | 2.97x | 1.00x | 1.00x |
| spark_weno | 0.586 ms | vectorised | 0.79x | 2.27x | 2.72x | 0.82x | 0.84x |
| spmv | 7.11 us | scalar | 1.13x | 1.20x | 0.98x | 1.08x | 1.00x |
| syrk | 0.192 ms | scalar | 0.97x | 1.79x | 1.79x | 0.76x | 0.96x |
| trmm | 0.388 ms | scalar | 1.00x | 1.00x | 1.00x | 0.68x | 0.30x |
| trmv | 8.93 us | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |

**large**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 0.28x |
| 3mm | 1.12e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.29x |
| atax | 23.9 ms | scalar | 1.00x | 1.26x | 1.26x | 0.78x | 1.00x |
| axpy | 12.9 ms | scalar | 1.02x | 1.12x | 1.12x | 1.11x | 1.00x |
| bicg | 64.7 ms | scalar | 1.18x | 1.00x | 1.00x | 1.00x | 1.00x |
| cg | 335 ms | scalar | 0.99x | 1.03x | 1.19x | 0.93x | 1.00x |
| cholesky | 154 ms | scalar | 1.00x | 1.07x | 3.89x | 0.62x | 1.00x |
| dot | 16.7 ms | scalar | 1.00x | 1.00x | 1.49x | 0.60x | 1.00x |
| fft | 95.2 ms | vectorised | 1.30x | 0.50x | 0.88x | 0.92x | 1.19x |
| gemm | 490 ms | scalar | 0.78x | 3.23x | 3.23x | 3.45x | 1.00x |
| gemver | 61.6 ms | scalar | 0.99x | 1.14x | 1.13x | 0.89x | 0.48x |
| gesummv | 36.5 ms | scalar | 0.99x | 1.00x | 1.00x | 1.00x | 0.99x |
| heat3d | 103 ms | scalar | 0.82x | 1.98x | 2.01x | 1.97x | 0.82x |
| histogram | 27.3 ms | scalar | 1.00x | 1.01x | 1.01x | 0.99x | 1.00x |
| jacobi1d | 108 ms | scalar | 1.00x | 2.40x | 2.39x | 2.40x | 1.00x |
| jacobi2d | 64.5 ms | scalar | 1.00x | 1.48x | 1.48x | 1.47x | 0.99x |
| lower_bound | 109 ms | scalar | 1.00x | 0.98x | 0.98x | 0.87x | 1.05x |
| lu | 184 ms | vectorised | 1.00x | 2.36x | 2.36x | 0.97x | 0.99x |
| mvt | 43.9 ms | scalar | 1.00x | 1.00x | 1.00x | 0.72x | 1.00x |
| ni_faceflux | 233 ms | vectorised | 0.76x | 1.80x | 2.46x | 2.23x | 0.90x |
| ni_flattening | 9.91 ms | vectorised | 0.92x | 0.97x | 1.79x | 1.29x | 0.95x |
| nrm2 | 31.9 ms | scalar | 1.00x | 0.99x | 2.21x | 0.60x | 1.00x |
| popcount | 13.5 ms | scalar | 0.03x | 1.03x | 1.03x | 1.18x | 0.03x |
| prefix_sum | 12.4 ms | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| scal | 22 ms | scalar | 0.98x | 1.46x | 1.46x | 1.47x | 1.00x |
| sort8 | 224 ms | scalar | 1.00x | 1.00x | 1.00x | 1.94x | 1.04x |
| spark_cfldt | 5.11 ms | vectorised | 0.91x | 1.00x | 1.04x | 1.02x | 1.01x |
| spark_faceflux | 211 ms | vectorised | 0.75x | 1.82x | 2.18x | 2.17x | 0.92x |
| spark_flattening | 17.7 ms | vectorised | 0.90x | 1.03x | 2.12x | 1.66x | 0.98x |
| spark_riemann | 29.7 ms | scalar | 0.97x | 1.06x | 1.15x | 1.27x | 0.98x |
| spark_rkupdate | 12.9 ms | scalar | 0.94x | 1.43x | 1.44x | 1.47x | 1.07x |
| spark_shockdetect | 14.1 ms | vectorised | 0.99x | 1.01x | 2.72x | 1.00x | 0.99x |
| spark_weno | 153 ms | vectorised | 0.75x | 2.24x | 2.69x | 0.77x | 0.84x |
| spmv | 49.6 ms | scalar | 1.00x | 1.00x | 0.87x | 1.08x | 1.00x |
| syrk | 505 ms | scalar | 0.99x | 1.09x | 1.09x | 0.95x | 0.99x |
| trmm | 1.13e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.79x | 0.36x |
| trmv | 8.71 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.31x |

## Passing cells that are wrong, crash or time out at the benchmark sizes

| model (run) | passing cells | not ok at benchmark sizes | share | wrong | crash | timeout |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | 25 | 2 | 8% | 0 | 0 | 2 |
| GLM-5.3-Flash (desc_lib) | 69 | 3 | 4% | 0 | 0 | 3 |
| Kimi-K3 (desc_lib) | 63 | 0 | 0% | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_lib) | 80 | 1 | 1% | 0 | 0 | 1 |
| MiMo-V2.6-Pro-RL (desc_lib) | 80 | 1 | 1% | 0 | 0 | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | 16 | 2 | 12% | 0 | 1 | 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | 3 | 1 | 33% | 0 | 0 | 1 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | 38 | 5 | 13% | 0 | 0 | 5 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | 52 | 10 | 19% | 1 | 0 | 9 |
| claude-haiku-5-5@thinking-on (desc_lib) | 80 | 5 | 6% | 0 | 0 | 5 |
| claude-opus-5-5@thinking-on (desc_lib) | 80 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_lib) | 77 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5@thinking-on (desc_lib) | 80 | 0 | 0% | 0 | 0 | 0 |
| claude-sonnet-5-5@thinking-on (desc_lib) | 80 | 5 | 6% | 0 | 0 | 5 |
| claude-sonnet-5@thinking-off (desc_lib) | 67 | 7 | 10% | 0 | 2 | 5 |
| claude-sonnet-5@thinking-on (desc_lib) | 80 | 6 | 8% | 0 | 1 | 5 |

<details><summary>cells</summary>

| model (run) | kernel | level | repeat | round | small | large |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | fft | L1 | 1 | 3 | ok | timeout |
| DeepSeek-V4-Flash (desc_lib) | fft | L1 | 4 | 5 | ok | timeout |
| GLM-5.3-Flash (desc_lib) | fft | L1 | 0 | 0 | ok | timeout |
| GLM-5.3-Flash (desc_lib) | fft | L1 | 3 | 3 | ok | timeout |
| GLM-5.3-Flash (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| Kimi-K3.1-Pro (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| MiMo-V2.6-Pro-RL (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | fft | L1 | 2 | 1 | ok | timeout |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | fft | L1 | 4 | 0 | ok | crash |
| Qwen3.8-27B@reasoning-none (desc_lib) | fft | L1 | 2 | 5 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | fft | L1 | 0 | 3 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | fft | L1 | 1 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | fft | L1 | 3 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | fft | L1 | 4 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | cg | L2 | 1 | 3 | wrong_large | wrong_large |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L1 | 0 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L1 | 1 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L1 | 4 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L2 | 4 | 1 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L3 | 1 | 5 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L3 | 3 | 0 | ok | timeout |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | fft | L3 | 4 | 0 | ok | timeout |
| claude-haiku-5-5@thinking-on (desc_lib) | fft | L1 | 0 | 0 | ok | timeout |
| claude-haiku-5-5@thinking-on (desc_lib) | fft | L1 | 1 | 0 | ok | timeout |
| claude-haiku-5-5@thinking-on (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-haiku-5-5@thinking-on (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| claude-haiku-5-5@thinking-on (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| claude-sonnet-5-5@thinking-on (desc_lib) | fft | L1 | 0 | 0 | ok | timeout |
| claude-sonnet-5-5@thinking-on (desc_lib) | fft | L1 | 1 | 0 | ok | timeout |
| claude-sonnet-5-5@thinking-on (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-sonnet-5-5@thinking-on (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| claude-sonnet-5-5@thinking-on (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L1 | 0 | 0 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L1 | 1 | 3 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L2 | 0 | 2 | ok | crash |
| claude-sonnet-5@thinking-off (desc_lib) | fft | L2 | 3 | 3 | ok | crash |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L1 | 0 | 0 | ok | timeout |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L1 | 1 | 0 | ok | timeout |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L1 | 2 | 0 | ok | timeout |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L1 | 3 | 0 | ok | timeout |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L1 | 4 | 0 | ok | timeout |
| claude-sonnet-5@thinking-on (desc_lib) | fft | L2 | 1 | 0 | ok | crash |

</details>

## Speedup over gcc-O2-v3 per model

| model (run) | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 25 | 0.26x [0.04, 0.68] | 8% | 88% | 8% |
| DeepSeek-V4-Flash (desc_lib) | large | 25 | 0.88x [0.66, 1.23] | 20% | 88% | 8% |
| GLM-5.3-Flash (desc_lib) | small | 69 | 0.90x [0.44, 1.38] | 58% | 86% | 6% |
| GLM-5.3-Flash (desc_lib) | large | 69 | 1.17x [0.71, 1.83] | 71% | 90% | 4% |
| Kimi-K3 (desc_lib) | small | 63 | 1.65x [1.27, 2.16] | 73% | 95% | 0% |
| Kimi-K3 (desc_lib) | large | 63 | 1.19x [0.72, 1.90] | 70% | 87% | 0% |
| Kimi-K3.1-Pro (desc_lib) | small | 80 | 1.07x [0.89, 1.30] | 56% | 98% | 1% |
| Kimi-K3.1-Pro (desc_lib) | large | 80 | 1.00x [0.83, 1.19] | 60% | 99% | 1% |
| MiMo-V2.6-Pro-RL (desc_lib) | small | 80 | 1.87x [1.66, 2.08] | 90% | 94% | 1% |
| MiMo-V2.6-Pro-RL (desc_lib) | large | 80 | 1.45x [0.70, 3.17] | 65% | 85% | 1% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | small | 16 | 0.88x [0.55, 1.40] | 56% | 81% | 6% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | large | 16 | 1.29x [0.92, 1.82] | 69% | 88% | 6% |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 3 | 0.03x [0.00, 0.68] | 0% | 67% | 33% |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 3 | 0.89x [0.89, 0.89] | 0% | 67% | 33% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 38 | 0.22x [0.04, 0.60] | 0% | 66% | 13% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 38 | 0.74x [0.53, 1.02] | 11% | 68% | 13% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 52 | 0.17x [0.02, 0.62] | 0% | 52% | 17% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 52 | 0.72x [0.52, 1.01] | 10% | 60% | 17% |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 80 | 0.63x [0.29, 0.97] | 32% | 94% | 6% |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 80 | 0.98x [0.93, 1.02] | 61% | 94% | 6% |
| claude-opus-5-5@thinking-on (desc_lib) | small | 80 | 1.33x [1.12, 1.85] | 64% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | large | 80 | 1.31x [0.98, 1.80] | 84% | 98% | 0% |
| claude-opus-5@thinking-off (desc_lib) | small | 77 | 1.94x [1.77, 2.27] | 95% | 96% | 1% |
| claude-opus-5@thinking-off (desc_lib) | large | 77 | 1.48x [0.63, 3.47] | 73% | 81% | 0% |
| claude-opus-5@thinking-on (desc_lib) | small | 80 | 2.82x [2.43, 3.38] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | large | 80 | 1.73x [0.63, 4.85] | 75% | 79% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 80 | 0.66x [0.35, 1.01] | 46% | 89% | 6% |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 80 | 1.06x [0.98, 1.15] | 68% | 94% | 6% |
| claude-sonnet-5@thinking-off (desc_lib) | small | 67 | 0.41x [0.16, 0.81] | 10% | 69% | 7% |
| claude-sonnet-5@thinking-off (desc_lib) | large | 67 | 1.07x [0.96, 1.14] | 55% | 90% | 7% |
| claude-sonnet-5@thinking-on (desc_lib) | small | 80 | 0.51x [0.24, 0.80] | 6% | 91% | 6% |
| claude-sonnet-5@thinking-on (desc_lib) | large | 80 | 0.97x [0.85, 1.11] | 38% | 92% | 6% |

## Speedup per model and level

| model (run) | level | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | L0 | small | 6 | 0.66x [0.56, 0.84] | 33% | 100% | 0% |
| DeepSeek-V4-Flash (desc_lib) | L0 | large | 6 | 0.87x [0.57, 1.23] | 67% | 100% | 0% |
| DeepSeek-V4-Flash (desc_lib) | L1 | small | 6 | 0.07x [0.00, 0.74] | 0% | 67% | 33% |
| DeepSeek-V4-Flash (desc_lib) | L1 | large | 6 | 0.79x [0.65, 0.95] | 0% | 67% | 33% |
| DeepSeek-V4-Flash (desc_lib) | L2 | small | 4 | 0.73x [0.68, 0.79] | 0% | 100% | 0% |
| DeepSeek-V4-Flash (desc_lib) | L2 | large | 4 | 0.84x [0.73, 0.97] | 0% | 100% | 0% |
| DeepSeek-V4-Flash (desc_lib) | L3 | small | 9 | 0.60x [0.56, 0.69] | 0% | 89% | 0% |
| DeepSeek-V4-Flash (desc_lib) | L3 | large | 9 | 0.83x [0.63, 1.22] | 11% | 89% | 0% |
| GLM-5.3-Flash (desc_lib) | L0 | small | 19 | 1.01x [0.85, 1.20] | 47% | 95% | 0% |
| GLM-5.3-Flash (desc_lib) | L0 | large | 19 | 0.99x [0.72, 1.35] | 63% | 95% | 0% |
| GLM-5.3-Flash (desc_lib) | L1 | small | 19 | 0.67x [0.08, 2.21] | 68% | 84% | 16% |
| GLM-5.3-Flash (desc_lib) | L1 | large | 19 | 1.34x [0.83, 2.06] | 68% | 84% | 16% |
| GLM-5.3-Flash (desc_lib) | L2 | small | 16 | 1.20x [0.87, 1.67] | 56% | 88% | 6% |
| GLM-5.3-Flash (desc_lib) | L2 | large | 16 | 1.03x [0.56, 1.77] | 62% | 88% | 0% |
| GLM-5.3-Flash (desc_lib) | L3 | small | 15 | 1.12x [0.63, 2.01] | 60% | 73% | 0% |
| GLM-5.3-Flash (desc_lib) | L3 | large | 15 | 1.35x [0.61, 2.90] | 93% | 93% | 0% |
| Kimi-K3 (desc_lib) | L0 | small | 16 | 1.33x [0.82, 2.16] | 56% | 94% | 0% |
| Kimi-K3 (desc_lib) | L0 | large | 16 | 1.10x [0.83, 1.68] | 75% | 94% | 0% |
| Kimi-K3 (desc_lib) | L1 | small | 15 | 1.70x [1.16, 2.14] | 80% | 93% | 0% |
| Kimi-K3 (desc_lib) | L1 | large | 15 | 1.40x [0.47, 2.83] | 73% | 80% | 0% |
| Kimi-K3 (desc_lib) | L2 | small | 16 | 1.89x [1.43, 2.37] | 81% | 100% | 0% |
| Kimi-K3 (desc_lib) | L2 | large | 16 | 1.18x [0.72, 1.95] | 62% | 88% | 0% |
| Kimi-K3 (desc_lib) | L3 | small | 16 | 1.66x [1.37, 2.04] | 75% | 94% | 0% |
| Kimi-K3 (desc_lib) | L3 | large | 16 | 1.20x [0.56, 1.96] | 69% | 88% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L0 | small | 20 | 1.09x [0.87, 1.36] | 40% | 100% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L0 | large | 20 | 1.01x [0.78, 1.37] | 55% | 100% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L1 | small | 20 | 0.88x [0.45, 1.82] | 50% | 90% | 5% |
| Kimi-K3.1-Pro (desc_lib) | L1 | large | 20 | 0.98x [0.85, 1.15] | 65% | 95% | 5% |
| Kimi-K3.1-Pro (desc_lib) | L2 | small | 20 | 1.22x [0.95, 1.42] | 75% | 100% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L2 | large | 20 | 1.02x [0.80, 1.30] | 70% | 100% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L3 | small | 20 | 1.14x [0.89, 1.31] | 60% | 100% | 0% |
| Kimi-K3.1-Pro (desc_lib) | L3 | large | 20 | 1.01x [0.87, 1.21] | 50% | 100% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L0 | small | 20 | 1.79x [1.58, 2.02] | 85% | 95% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L0 | large | 20 | 1.25x [0.66, 2.16] | 60% | 80% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L1 | small | 20 | 1.65x [0.83, 2.35] | 90% | 95% | 5% |
| MiMo-V2.6-Pro-RL (desc_lib) | L1 | large | 20 | 1.49x [0.73, 3.17] | 70% | 85% | 5% |
| MiMo-V2.6-Pro-RL (desc_lib) | L2 | small | 20 | 1.94x [1.73, 2.18] | 90% | 90% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L2 | large | 20 | 1.48x [0.64, 3.50] | 65% | 80% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L3 | small | 20 | 2.14x [1.65, 2.66] | 95% | 95% | 0% |
| MiMo-V2.6-Pro-RL (desc_lib) | L3 | large | 20 | 1.61x [0.78, 4.21] | 65% | 95% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L0 | small | 3 | 1.57x [1.12, 2.20] | 100% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L0 | large | 3 | 1.13x [0.59, 2.14] | 67% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L1 | small | 4 | 0.16x [0.14, 0.19] | 25% | 50% | 25% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L1 | large | 4 | 0.78x [0.58, 1.04] | 25% | 50% | 25% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L2 | small | 4 | 1.53x [1.07, 2.35] | 75% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L2 | large | 4 | 1.23x [0.83, 2.13] | 75% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L3 | small | 5 | 1.12x [0.71, 2.30] | 40% | 80% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | L3 | large | 5 | 1.77x [1.51, 2.05] | 100% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L0 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L0 | large | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L1 | small | 2 | 0.03x [0.00, 0.57] | 0% | 50% | 50% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L1 | large | 2 | 0.82x [0.82, 0.82] | 0% | 50% | 50% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L2 | small | 1 | 0.82x [0.82, 0.82] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L2 | large | 1 | 0.97x [0.97, 0.97] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L3 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L3 | large | 0 | - | - | - | - |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L0 | small | 9 | 0.56x [0.47, 0.69] | 0% | 56% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L0 | large | 9 | 0.75x [0.53, 1.04] | 33% | 67% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L1 | small | 14 | 0.10x [0.00, 0.59] | 0% | 50% | 36% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L1 | large | 14 | 0.56x [0.38, 0.89] | 0% | 50% | 36% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L2 | small | 7 | 0.57x [0.51, 0.64] | 0% | 86% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L2 | large | 7 | 0.71x [0.54, 0.94] | 0% | 86% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L3 | small | 8 | 0.62x [0.52, 0.71] | 0% | 88% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L3 | large | 8 | 0.82x [0.58, 1.10] | 12% | 88% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L0 | small | 17 | 0.58x [0.44, 0.75] | 0% | 76% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L0 | large | 17 | 0.77x [0.51, 1.01] | 18% | 82% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L1 | small | 16 | 0.09x [0.00, 0.62] | 0% | 25% | 31% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L1 | large | 16 | 0.51x [0.29, 0.96] | 6% | 38% | 31% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L2 | small | 8 | 0.09x [0.00, 0.58] | 0% | 50% | 12% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L2 | large | 8 | 0.54x [0.39, 0.94] | 12% | 50% | 12% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L3 | small | 11 | 0.06x [0.00, 0.67] | 0% | 55% | 27% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | L3 | large | 11 | 0.71x [0.54, 0.95] | 0% | 64% | 27% |
| claude-haiku-5-5@thinking-on (desc_lib) | L0 | small | 20 | 0.83x [0.75, 0.89] | 10% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_lib) | L0 | large | 20 | 1.03x [0.93, 1.19] | 60% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_lib) | L1 | small | 20 | 0.20x [0.01, 0.92] | 5% | 75% | 25% |
| claude-haiku-5-5@thinking-on (desc_lib) | L1 | large | 20 | 0.93x [0.88, 0.99] | 40% | 75% | 25% |
| claude-haiku-5-5@thinking-on (desc_lib) | L2 | small | 20 | 1.04x [0.96, 1.11] | 65% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_lib) | L2 | large | 20 | 1.05x [0.91, 1.16] | 80% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_lib) | L3 | small | 20 | 0.92x [0.77, 1.08] | 50% | 100% | 0% |
| claude-haiku-5-5@thinking-on (desc_lib) | L3 | large | 20 | 0.91x [0.75, 1.04] | 65% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L0 | small | 20 | 1.17x [0.89, 1.81] | 40% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L0 | large | 20 | 1.23x [0.98, 1.81] | 85% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L1 | small | 20 | 1.23x [0.92, 1.72] | 65% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L1 | large | 20 | 1.06x [0.67, 1.69] | 75% | 95% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L2 | small | 20 | 1.42x [1.07, 1.90] | 70% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L2 | large | 20 | 1.54x [1.09, 2.16] | 95% | 95% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L3 | small | 20 | 1.54x [1.24, 1.97] | 80% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L3 | large | 20 | 1.48x [1.01, 2.16] | 80% | 100% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L0 | small | 19 | 1.67x [1.40, 2.03] | 89% | 95% | 5% |
| claude-opus-5@thinking-off (desc_lib) | L0 | large | 19 | 1.18x [0.50, 2.38] | 63% | 74% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L1 | small | 20 | 1.98x [1.55, 2.55] | 95% | 95% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L1 | large | 20 | 1.51x [0.72, 3.37] | 80% | 85% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L2 | small | 19 | 2.19x [1.72, 2.83] | 95% | 95% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L2 | large | 19 | 1.56x [0.59, 4.36] | 74% | 74% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L3 | small | 19 | 2.00x [1.69, 2.36] | 100% | 100% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L3 | large | 19 | 1.75x [0.75, 4.14] | 74% | 89% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L0 | small | 20 | 2.85x [2.26, 4.13] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L0 | large | 20 | 1.72x [0.62, 5.22] | 75% | 75% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L1 | small | 20 | 3.04x [2.55, 3.73] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L1 | large | 20 | 1.80x [0.66, 4.98] | 75% | 80% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L2 | small | 20 | 2.98x [2.52, 3.55] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L2 | large | 20 | 1.74x [0.63, 4.83] | 75% | 80% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L3 | small | 20 | 2.46x [2.21, 2.73] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L3 | large | 20 | 1.65x [0.62, 4.41] | 75% | 80% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L0 | small | 20 | 1.00x [0.90, 1.08] | 40% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L0 | large | 20 | 1.05x [0.99, 1.13] | 60% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L1 | small | 20 | 0.22x [0.01, 1.06] | 30% | 75% | 25% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L1 | large | 20 | 1.04x [0.99, 1.13] | 60% | 75% | 25% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L2 | small | 20 | 0.95x [0.77, 1.14] | 60% | 90% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L2 | large | 20 | 1.13x [0.98, 1.32] | 85% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L3 | small | 20 | 0.93x [0.69, 1.25] | 55% | 90% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | L3 | large | 20 | 1.03x [0.93, 1.15] | 65% | 100% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L0 | small | 19 | 0.67x [0.42, 0.99] | 16% | 74% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L0 | large | 19 | 1.11x [0.97, 1.28] | 79% | 100% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L1 | small | 16 | 0.14x [0.01, 0.80] | 6% | 38% | 31% |
| claude-sonnet-5@thinking-off (desc_lib) | L1 | large | 16 | 1.15x [0.82, 1.45] | 56% | 69% | 31% |
| claude-sonnet-5@thinking-off (desc_lib) | L2 | small | 16 | 0.62x [0.42, 0.88] | 6% | 75% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L2 | large | 16 | 0.99x [0.90, 1.10] | 44% | 88% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L3 | small | 16 | 0.74x [0.61, 0.87] | 12% | 88% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L3 | large | 16 | 0.97x [0.91, 1.06] | 38% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L0 | small | 20 | 0.75x [0.68, 0.83] | 10% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L0 | large | 20 | 1.05x [0.90, 1.21] | 55% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L1 | small | 20 | 0.17x [0.01, 0.89] | 10% | 75% | 25% |
| claude-sonnet-5@thinking-on (desc_lib) | L1 | large | 20 | 0.89x [0.76, 0.99] | 25% | 75% | 25% |
| claude-sonnet-5@thinking-on (desc_lib) | L2 | small | 20 | 0.76x [0.71, 0.82] | 5% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L2 | large | 20 | 0.90x [0.77, 1.03] | 30% | 95% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L3 | small | 20 | 0.70x [0.66, 0.76] | 0% | 90% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L3 | large | 20 | 0.97x [0.86, 1.16] | 40% | 100% | 0% |

## Speedup per kernel category (all models)

| category | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| library | small | 970 | 0.89x [0.50, 1.26] | 51% | 89% | 5% |
| library | large | 970 | 1.12x [0.82, 1.51] | 59% | 87% | 4% |

## LLM asm vs other code: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster. Kernels where both sides have timed code.

| asm model (run) | size | vs same model's C (gcc O2 v3) | vs hand.S | vs gcc O3 native | vs gcc O3 native fast-math | vs clang O3 native |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | - | 0.28x [0.05, 0.69] | 0.16x [0.04, 0.52] | 0.13x [0.05, 0.24] | 0.31x [0.04, 1.14] |
| DeepSeek-V4-Flash (desc_lib) | large | - | 0.84x [0.67, 1.03] | 0.82x [0.28, 2.46] | 0.44x [0.22, 1.40] | 1.08x [0.68, 1.38] |
| GLM-5.3-Flash (desc_lib) | small | - | 0.95x [0.48, 1.41] | 0.60x [0.34, 1.04] | 0.47x [0.37, 0.67] | 0.99x [0.42, 1.82] |
| GLM-5.3-Flash (desc_lib) | large | - | 1.12x [0.62, 1.83] | 1.09x [0.78, 1.56] | 0.66x [0.53, 0.84] | 1.38x [0.76, 2.64] |
| Kimi-K3 (desc_lib) | small | - | 1.75x [1.33, 2.31] | 1.11x [0.91, 1.47] | 0.87x [0.46, 1.32] | 1.83x [1.36, 2.30] |
| Kimi-K3 (desc_lib) | large | - | 1.14x [0.63, 1.91] | 1.12x [0.95, 1.40] | 0.68x [0.51, 0.89] | 1.41x [0.81, 2.58] |
| Kimi-K3.1-Pro (desc_lib) | small | - | 1.14x [0.93, 1.39] | 0.72x [0.54, 0.97] | 0.56x [0.29, 0.93] | 1.19x [0.98, 1.38] |
| Kimi-K3.1-Pro (desc_lib) | large | - | 0.96x [0.73, 1.20] | 0.94x [0.63, 1.36] | 0.57x [0.31, 0.88] | 1.19x [0.94, 1.52] |
| MiMo-V2.6-Pro-RL (desc_lib) | small | - | 1.99x [1.80, 2.11] | 1.25x [0.87, 1.62] | 0.98x [0.63, 1.46] | 2.07x [1.56, 3.03] |
| MiMo-V2.6-Pro-RL (desc_lib) | large | - | 1.39x [0.62, 3.18] | 1.36x [0.93, 2.50] | 0.82x [0.64, 0.97] | 1.71x [0.75, 4.59] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | small | - | 0.93x [0.58, 1.50] | 0.59x [0.40, 0.95] | 0.46x [0.26, 0.71] | 0.97x [0.53, 1.42] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | large | - | 1.24x [0.84, 1.83] | 1.21x [0.89, 1.66] | 0.74x [0.53, 0.90] | 1.53x [1.00, 2.62] |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | - | 0.03x [0.00, 0.68] | 0.02x [0.00, 0.52] | 0.02x [0.00, 0.20] | 0.04x [0.00, 1.16] |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | - | 0.89x [0.89, 0.89] | 0.84x [0.84, 0.84] | 0.23x [0.23, 0.23] | 1.45x [1.45, 1.45] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | - | 0.23x [0.04, 0.62] | 0.15x [0.03, 0.44] | 0.12x [0.03, 0.25] | 0.24x [0.03, 0.91] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | - | 0.71x [0.54, 0.93] | 0.69x [0.31, 1.60] | 0.42x [0.23, 0.86] | 0.87x [0.56, 1.35] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | - | 0.19x [0.02, 0.63] | 0.12x [0.01, 0.48] | 0.09x [0.02, 0.26] | 0.19x [0.02, 0.93] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | - | 0.69x [0.52, 0.92] | 0.68x [0.29, 1.54] | 0.41x [0.22, 0.82] | 0.85x [0.55, 1.34] |
| claude-haiku-5-5@thinking-on (desc_lib) | small | - | 0.66x [0.32, 1.02] | 0.42x [0.24, 0.72] | 0.33x [0.25, 0.46] | 0.69x [0.28, 1.31] |
| claude-haiku-5-5@thinking-on (desc_lib) | large | - | 0.94x [0.81, 1.02] | 0.92x [0.52, 1.55] | 0.56x [0.30, 0.93] | 1.16x [1.00, 1.47] |
| claude-opus-5-5@thinking-on (desc_lib) | small | - | 1.41x [1.15, 2.04] | 0.89x [0.86, 0.92] | 0.70x [0.43, 1.09] | 1.47x [1.00, 2.16] |
| claude-opus-5-5@thinking-on (desc_lib) | large | - | 1.26x [0.87, 1.81] | 1.23x [0.98, 1.55] | 0.75x [0.47, 0.97] | 1.55x [1.05, 2.33] |
| claude-opus-5@thinking-off (desc_lib) | small | - | 2.06x [1.90, 2.32] | 1.30x [0.83, 1.77] | 1.02x [0.70, 1.63] | 2.14x [1.63, 3.42] |
| claude-opus-5@thinking-off (desc_lib) | large | - | 1.42x [0.56, 3.47] | 1.39x [0.86, 2.66] | 0.84x [0.59, 1.10] | 1.75x [0.68, 5.02] |
| claude-opus-5@thinking-on (desc_lib) | small | - | 2.99x [2.69, 3.44] | 1.89x [1.13, 2.65] | 1.48x [0.99, 2.42] | 3.12x [2.45, 4.96] |
| claude-opus-5@thinking-on (desc_lib) | large | - | 1.66x [0.56, 4.86] | 1.62x [0.89, 3.72] | 0.98x [0.60, 1.43] | 2.04x [0.68, 7.02] |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | - | 0.70x [0.39, 1.05] | 0.44x [0.27, 0.73] | 0.35x [0.25, 0.51] | 0.73x [0.34, 1.22] |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | - | 1.01x [0.87, 1.15] | 0.99x [0.61, 1.61] | 0.60x [0.30, 1.00] | 1.25x [1.09, 1.50] |
| claude-sonnet-5@thinking-off (desc_lib) | small | - | 0.43x [0.17, 0.84] | 0.27x [0.12, 0.61] | 0.21x [0.14, 0.41] | 0.45x [0.17, 0.94] |
| claude-sonnet-5@thinking-off (desc_lib) | large | - | 1.03x [0.93, 1.14] | 1.00x [0.58, 1.81] | 0.61x [0.33, 1.01] | 1.27x [1.03, 1.64] |
| claude-sonnet-5@thinking-on (desc_lib) | small | - | 0.54x [0.26, 0.82] | 0.34x [0.19, 0.62] | 0.27x [0.21, 0.39] | 0.57x [0.22, 1.11] |
| claude-sonnet-5@thinking-on (desc_lib) | large | - | 0.93x [0.85, 1.01] | 0.91x [0.45, 1.86] | 0.55x [0.28, 1.00] | 1.14x [0.89, 1.47] |

## Fortran baselines: speedup over gcc-O2-v3

The original Flash-X routines (Spark; NewImpl where it agrees with Spark) built with FFLAGS_OPT and called through hydro/fortran_shim.c. fortran-spark and fortran-ni keep the Flash-X arrays between calls and copy the read-only pencil into them once (in/out state on every call); the -asis variants are the verification wrappers, which allocate the arrays and copy the pencil on every call. Values < 1: slower than gcc on ref.c.

**small**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 0.889 ms | - | 0.72x | - | 0.53x |
| ni_flattening | 15.7 us | - | 1.12x | - | 0.43x |
| spark_cfldt | 17.8 us | 0.87x | 0.43x | 0.46x | 0.26x |
| spark_faceflux | 0.791 ms | 0.41x | - | 0.30x | - |
| spark_flattening | 50.6 us | 1.30x | - | 0.86x | - |
| spark_riemann | 0.102 ms | 0.43x | 0.51x | 0.11x | 0.24x |
| spark_rkupdate | 47.1 us | 0.20x | 0.25x | 0.08x | 0.09x |
| spark_shockdetect | 53.1 us | 1.30x | 0.48x | 0.90x | 0.39x |
| spark_weno | 0.586 ms | 0.31x | 0.41x | 0.23x | 0.35x |

**large**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 233 ms | - | 0.72x | - | 0.64x |
| ni_flattening | 9.91 ms | - | 1.34x | - | 0.45x |
| spark_cfldt | 5.11 ms | 0.69x | 0.43x | 0.17x | 0.17x |
| spark_faceflux | 211 ms | 0.42x | - | 0.37x | - |
| spark_flattening | 17.7 ms | 1.32x | - | 0.52x | - |
| spark_riemann | 29.7 ms | 0.42x | 0.53x | 0.22x | 0.35x |
| spark_rkupdate | 12.9 ms | 0.09x | 0.24x | 0.06x | 0.15x |
| spark_shockdetect | 14.1 ms | 0.77x | 0.43x | 0.36x | 0.29x |
| spark_weno | 153 ms | 0.31x | 0.41x | 0.28x | 0.38x |

## LLM asm vs the Fortran: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster than the Flash-X routine. Kernels with a Fortran baseline.

| asm model (run) | size | vs Spark Fortran | kernels | vs NewImpl Fortran | kernels |
|---|---|---|---|---|---|

## Library baselines: speedup over gcc-O2-v3

The kernel computed by an expert library through kernels/desc/common/blas_shim.c (openblas: OpenBLAS serial build, CBLAS row-major, its LAPACK for cholesky and lu) or kernels/desc/common/fftw_shim.c (fftw: FFTW 3, plan made outside the timed calls); kernels that are several BLAS operations call them in the order of ref.c.

**small**

| kernel | gcc-O2-v3 | openblas | fftw |
|---|---|---|---|
| 2mm | 0.466 ms | 13.36x | - |
| 3mm | 0.703 ms | 13.10x | - |
| atax | 20.9 us | 6.72x | - |
| axpy | 3.26 us | 2.07x | - |
| bicg | 52 us | 16.55x | - |
| cholesky | 95.6 us | 3.72x | - |
| dot | 7.44 us | 5.92x | - |
| fft | 75 us | - | 6.23x |
| gemm | 0.479 ms | 11.29x | - |
| gemver | 37.8 us | 4.51x | - |
| gesummv | 29.9 us | 15.83x | - |
| lu | 0.165 ms | 2.62x | - |
| mvt | 23.6 us | 8.32x | - |
| nrm2 | 14.9 us | 1.50x | - |
| scal | 5.61 us | 3.69x | - |
| syrk | 0.192 ms | 7.29x | - |
| trmm | 0.388 ms | 9.62x | - |
| trmv | 8.93 us | 2.83x | - |

**large**

| kernel | gcc-O2-v3 | openblas | fftw |
|---|---|---|---|
| 2mm | 1.07e+03 ms | 21.57x | - |
| 3mm | 1.12e+03 ms | 21.50x | - |
| atax | 23.9 ms | 2.16x | - |
| axpy | 12.9 ms | 1.13x | - |
| bicg | 64.7 ms | 5.86x | - |
| cholesky | 154 ms | 14.96x | - |
| dot | 16.7 ms | 1.37x | - |
| fft | 95.2 ms | - | 6.24x |
| gemm | 490 ms | 11.31x | - |
| gemver | 61.6 ms | 2.48x | - |
| gesummv | 36.5 ms | 6.15x | - |
| lu | 184 ms | 8.67x | - |
| mvt | 43.9 ms | 4.18x | - |
| nrm2 | 31.9 ms | 1.45x | - |
| scal | 22 ms | 1.52x | - |
| syrk | 505 ms | 13.09x | - |
| trmm | 1.13e+03 ms | 25.01x | - |
| trmv | 8.71 ms | 2.91x | - |

## LLM asm vs the libraries: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster than the library. Kernels with a library baseline.

| asm model (run) | size | vs openblas | kernels | vs fftw | kernels |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 0.21x [0.18, 0.23] | 2 | 0.01x [0.01, 0.01] | 1 |
| DeepSeek-V4-Flash (desc_lib) | large | 0.07x [0.06, 0.08] | 2 | 0.20x [0.20, 0.20] | 1 |
| GLM-5.3-Flash (desc_lib) | small | 0.38x [0.33, 0.44] | 2 | 0.05x [0.05, 0.05] | 1 |
| GLM-5.3-Flash (desc_lib) | large | 0.15x [0.13, 0.19] | 2 | 0.09x [0.09, 0.09] | 1 |
| Kimi-K3 (desc_lib) | small | 0.54x [0.34, 0.85] | 2 | 0.20x [0.20, 0.20] | 1 |
| Kimi-K3 (desc_lib) | large | 0.17x [0.11, 0.25] | 2 | 0.09x [0.09, 0.09] | 1 |
| Kimi-K3.1-Pro (desc_lib) | small | 0.32x [0.22, 0.46] | 2 | 0.15x [0.15, 0.15] | 1 |
| Kimi-K3.1-Pro (desc_lib) | large | 0.10x [0.07, 0.15] | 2 | 0.12x [0.12, 0.12] | 1 |
| MiMo-V2.6-Pro-RL (desc_lib) | small | 0.62x [0.55, 0.70] | 2 | 0.25x [0.25, 0.25] | 1 |
| MiMo-V2.6-Pro-RL (desc_lib) | large | 0.24x [0.24, 0.24] | 2 | 0.08x [0.08, 0.08] | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | small | 0.32x [0.19, 0.52] | 2 | 0.07x [0.07, 0.07] | 1 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | large | 0.16x [0.12, 0.21] | 2 | 0.13x [0.13, 0.13] | 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 0.18x [0.18, 0.18] | 1 | 0.00x [0.00, 0.00] | 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 0.06x [0.06, 0.06] | 1 | - | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 0.18x [0.17, 0.20] | 2 | 0.00x [0.00, 0.00] | 1 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 0.06x [0.06, 0.06] | 2 | 0.19x [0.19, 0.19] | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 0.18x [0.17, 0.18] | 2 | 0.00x [0.00, 0.00] | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 0.06x [0.05, 0.06] | 2 | 0.17x [0.17, 0.17] | 1 |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 0.28x [0.23, 0.34] | 2 | 0.03x [0.03, 0.03] | 1 |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 0.09x [0.07, 0.11] | 2 | 0.14x [0.14, 0.14] | 1 |
| claude-opus-5-5@thinking-on (desc_lib) | small | 0.51x [0.31, 0.83] | 2 | 0.18x [0.18, 0.18] | 1 |
| claude-opus-5-5@thinking-on (desc_lib) | large | 0.16x [0.10, 0.25] | 2 | 0.14x [0.14, 0.14] | 1 |
| claude-opus-5@thinking-off (desc_lib) | small | 0.66x [0.66, 0.66] | 2 | 0.29x [0.29, 0.29] | 1 |
| claude-opus-5@thinking-off (desc_lib) | large | 0.25x [0.23, 0.28] | 2 | 0.07x [0.07, 0.07] | 1 |
| claude-opus-5@thinking-on (desc_lib) | small | 0.93x [0.88, 0.98] | 2 | 0.42x [0.42, 0.42] | 1 |
| claude-opus-5@thinking-on (desc_lib) | large | 0.33x [0.26, 0.42] | 2 | 0.07x [0.07, 0.07] | 1 |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 0.26x [0.21, 0.33] | 2 | 0.04x [0.04, 0.04] | 1 |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 0.10x [0.07, 0.14] | 2 | 0.15x [0.15, 0.15] | 1 |
| claude-sonnet-5@thinking-off (desc_lib) | small | 0.17x [0.16, 0.17] | 2 | 0.02x [0.02, 0.02] | 1 |
| claude-sonnet-5@thinking-off (desc_lib) | large | 0.10x [0.08, 0.13] | 2 | 0.18x [0.18, 0.18] | 1 |
| claude-sonnet-5@thinking-on (desc_lib) | small | 0.23x [0.20, 0.26] | 2 | 0.03x [0.03, 0.03] | 1 |
| claude-sonnet-5@thinking-on (desc_lib) | large | 0.08x [0.07, 0.09] | 2 | 0.19x [0.19, 0.19] | 1 |

## Reasoning on vs off: speed of cells where both pass (on / off) and pass-and-within-2x

| off | on | size | matched cells | both pass and timed | speed on / off [95% CI] | pass & within 2x, off | pass & within 2x, on | on - off [95% CI] |
|---|---|---|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 80 | 30 | 0.73x [0.48, 1.03] | 31% | 34% | +3 pts [-10, +15] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 80 | 24 | 0.88x [0.80, 1.01] | 32% | 39% | +6 pts [+0, +15] |
| claude-opus-5@thinking-off (desc_lib) | claude-opus-5@thinking-on (desc_lib) | small | 80 | 77 | 1.45x [1.37, 1.50] | 92% | 100% | +7 pts [+3, +12] |
| claude-opus-5@thinking-off (desc_lib) | claude-opus-5@thinking-on (desc_lib) | large | 80 | 77 | 1.17x [1.00, 1.40] | 78% | 79% | +1 pts [-6, +7] |
| claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) | small | 80 | 67 | 1.13x [0.89, 1.41] | 55% | 90% | +35 pts [+22, +55] |
| claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) | large | 80 | 59 | 0.90x [0.79, 1.02] | 75% | 92% | +18 pts [+6, +28] |

## First-try passes vs passes after repair (speed of the final passing code)

Ratio > 1: first-try code is faster. Kernels where a model has both kinds of passes.

| model (run) | size | first-try passes timed | repaired passes timed | kernels with both | geomean first try | geomean repaired | first / repaired |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 10 | 15 | 2 | 0.59x [0.54, 0.65] | 0.27x [0.04, 0.71] | 0.86x [0.81, 0.92] |
| DeepSeek-V4-Flash (desc_lib) | large | 10 | 13 | 2 | 0.65x [0.55, 0.77] | 0.96x [0.76, 1.23] | 0.77x [0.73, 0.81] |
| GLM-5.3-Flash (desc_lib) | small | 21 | 48 | 4 | 0.86x [0.29, 1.92] | 0.98x [0.63, 1.24] | 0.88x [0.46, 1.56] |
| GLM-5.3-Flash (desc_lib) | large | 19 | 47 | 4 | 1.21x [0.75, 1.62] | 1.14x [0.68, 1.90] | 1.06x [0.85, 1.28] |
| Kimi-K3 (desc_lib) | small | 49 | 14 | 3 | 1.53x [1.24, 2.27] | 1.76x [1.46, 2.10] | 0.92x [0.73, 1.08] |
| Kimi-K3 (desc_lib) | large | 49 | 14 | 3 | 1.25x [0.54, 2.20] | 1.21x [0.73, 1.97] | 0.98x [0.86, 1.07] |
| Kimi-K3.1-Pro (desc_lib) | small | 78 | 2 | 2 | 1.07x [0.89, 1.29] | 1.57x [0.77, 3.22] | 0.82x [0.41, 1.62] |
| Kimi-K3.1-Pro (desc_lib) | large | 77 | 2 | 2 | 1.00x [0.83, 1.22] | 1.16x [0.81, 1.67] | 1.00x [0.62, 1.62] |
| MiMo-V2.6-Pro-RL (desc_lib) | small | 43 | 37 | 4 | 1.81x [1.34, 2.31] | 2.04x [1.80, 2.26] | 0.89x [0.66, 1.18] |
| MiMo-V2.6-Pro-RL (desc_lib) | large | 42 | 37 | 4 | 1.43x [0.68, 3.13] | 1.48x [0.72, 3.27] | 0.96x [0.93, 1.00] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | small | 3 | 13 | 2 | 1.51x [1.08, 2.11] | 0.78x [0.43, 1.33] | 2.47x [1.71, 3.57] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | large | 2 | 12 | 2 | 1.11x [0.61, 2.04] | 1.31x [0.96, 1.80] | 0.89x [0.69, 1.14] |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 1 | 2 | 1 | 0.57x [0.57, 0.57] | 0.03x [0.00, 0.82] | 0.70x [0.70, 0.70] |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 1 | 1 | 1 | 0.82x [0.82, 0.82] | 0.97x [0.97, 0.97] | 0.84x [0.84, 0.84] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 14 | 24 | 3 | 0.06x [0.00, 0.62] | 0.28x [0.07, 0.62] | 0.26x [0.02, 0.95] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 12 | 21 | 2 | 0.62x [0.43, 0.89] | 0.75x [0.54, 1.02] | 0.88x [0.78, 0.99] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 22 | 29 | 3 | 0.09x [0.00, 0.67] | 0.21x [0.03, 0.64] | 0.55x [0.20, 0.94] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 17 | 25 | 3 | 0.78x [0.41, 1.20] | 0.73x [0.53, 0.99] | 0.99x [0.83, 1.16] |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 67 | 13 | 3 | 0.60x [0.26, 0.97] | 0.92x [0.83, 0.99] | 0.57x [0.17, 1.06] |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 62 | 13 | 3 | 0.99x [0.93, 1.04] | 0.95x [0.89, 0.99] | 1.03x [1.02, 1.07] |
| claude-opus-5-5@thinking-on (desc_lib) | small | 72 | 8 | 2 | 1.38x [1.12, 1.85] | 0.97x [0.85, 1.11] | 1.26x [1.01, 1.56] |
| claude-opus-5-5@thinking-on (desc_lib) | large | 72 | 8 | 2 | 1.37x [0.97, 1.92] | 1.06x [0.99, 1.14] | 1.30x [0.96, 1.76] |
| claude-opus-5@thinking-off (desc_lib) | small | 45 | 32 | 4 | 1.85x [1.69, 2.11] | 2.18x [1.95, 2.48] | 0.85x [0.78, 0.93] |
| claude-opus-5@thinking-off (desc_lib) | large | 45 | 32 | 4 | 1.45x [0.64, 3.29] | 1.50x [0.61, 3.67] | 0.97x [0.90, 1.04] |
| claude-opus-5@thinking-on (desc_lib) | small | 77 | 3 | 3 | 2.80x [2.42, 3.35] | 3.42x [2.51, 4.72] | 0.83x [0.77, 0.92] |
| claude-opus-5@thinking-on (desc_lib) | large | 77 | 3 | 3 | 1.72x [0.63, 4.84] | 3.01x [1.73, 6.55] | 0.92x [0.87, 0.95] |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 79 | 1 | 1 | 0.66x [0.35, 1.01] | 1.18x [1.18, 1.18] | 0.93x [0.93, 0.93] |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 74 | 1 | 1 | 1.06x [0.98, 1.15] | 1.16x [1.16, 1.16] | 0.93x [0.93, 0.93] |
| claude-sonnet-5@thinking-off (desc_lib) | small | 32 | 35 | 4 | 0.37x [0.11, 0.80] | 0.50x [0.31, 0.80] | 0.74x [0.36, 1.12] |
| claude-sonnet-5@thinking-off (desc_lib) | large | 28 | 32 | 4 | 1.05x [0.94, 1.15] | 1.10x [0.97, 1.23] | 0.95x [0.87, 1.05] |
| claude-sonnet-5@thinking-on (desc_lib) | small | 71 | 9 | 4 | 0.51x [0.22, 0.80] | 0.69x [0.59, 0.80] | 0.74x [0.35, 1.15] |
| claude-sonnet-5@thinking-on (desc_lib) | large | 65 | 9 | 4 | 0.97x [0.85, 1.12] | 0.96x [0.85, 1.13] | 1.01x [0.98, 1.05] |

## Combined measure: passes and is within 2x of gcc at both sizes (share of all answered cells)

| model (run) | cells | pass, first try | pass & within 2x, first try [95% CI] | pass, after repair | pass & within 2x, after repair [95% CI] |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | 80 | 12% | 11.25% [0.00, 23.75] | 31% | 27.50% [7.50, 48.75] |
| GLM-5.3-Flash (desc_lib) | 80 | 26% | 21.25% [20.00, 23.75] | 86% | 71.25% [50.00, 88.75] |
| Kimi-K3 (desc_lib) | 65 | 75% | 61.54% [40.00, 77.50] | 97% | 83.08% [56.00, 100.00] |
| Kimi-K3.1-Pro (desc_lib) | 80 | 98% | 95.00% [91.25, 98.75] | 100% | 97.50% [95.00, 100.00] |
| MiMo-V2.6-Pro-RL (desc_lib) | 80 | 54% | 42.50% [22.50, 63.75] | 100% | 80.00% [53.75, 95.00] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | 80 | 4% | 2.50% [0.00, 5.00] | 20% | 15.00% [7.50, 22.50] |
| Qwen3.8-27B@reasoning-none (desc_lib) | 80 | 1% | 1.25% [0.00, 3.75] | 4% | 2.50% [0.00, 7.50] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | 80 | 18% | 12.50% [0.00, 37.50] | 48% | 31.25% [8.75, 68.75] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | 80 | 28% | 16.25% [0.00, 45.00] | 65% | 33.75% [10.00, 71.25] |
| claude-haiku-5-5@thinking-on (desc_lib) | 80 | 84% | 77.50% [60.00, 95.00] | 100% | 93.75% [81.25, 100.00] |
| claude-opus-5-5@thinking-on (desc_lib) | 80 | 90% | 87.50% [75.00, 97.50] | 100% | 97.50% [92.50, 100.00] |
| claude-opus-5@thinking-off (desc_lib) | 80 | 56% | 38.75% [17.50, 60.00] | 96% | 75.00% [41.25, 96.25] |
| claude-opus-5@thinking-on (desc_lib) | 80 | 96% | 75.00% [35.00, 95.00] | 100% | 78.75% [36.25, 100.00] |
| claude-sonnet-5-5@thinking-on (desc_lib) | 80 | 99% | 87.50% [77.50, 97.50] | 100% | 88.75% [77.50, 100.00] |
| claude-sonnet-5@thinking-off (desc_lib) | 80 | 40% | 23.75% [17.50, 28.75] | 84% | 55.00% [37.50, 72.50] |
| claude-sonnet-5@thinking-on (desc_lib) | 80 | 89% | 80.00% [70.00, 90.00] | 100% | 90.00% [76.25, 98.75] |

## Static SIMD profile of the passing code (disassembly of the timed object)

packed share = packed / (packed + scalar) vector arithmetic instructions (add, mul, FMA, ...), static count; vectorised code keeps a scalar remainder loop, so gcc -O3 lands at 0.4-0.5. Integer kernels without vector arithmetic count as 0.

| model (run) | programs | use ymm | use FMA | mean packed share | vectorised (any packed arithmetic) | small: vectorised | small: scalar only | large: vectorised | large: scalar only |
|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | 25 | 4% | 0% | 0.14 | 40% | 0.02x [0.00, 0.61] | 0.28x [0.12, 0.68] | 0.66x [0.66, 0.66] | 1.02x [0.85, 1.23] |
| GLM-5.3-Flash (desc_lib) | 69 | 55% | 0% | 0.43 | 74% | 1.01x [0.42, 1.81] | 0.86x [0.79, 0.93] | 1.32x [0.62, 2.72] | 1.05x [0.94, 1.27] |
| Kimi-K3 (desc_lib) | 63 | 60% | 0% | 0.50 | 75% | 2.03x [1.67, 2.35] | 0.70x [0.58, 0.84] | 1.39x [0.67, 3.22] | 1.05x [0.99, 1.12] |
| Kimi-K3.1-Pro (desc_lib) | 80 | 18% | 0% | 0.33 | 52% | 1.36x [0.91, 2.24] | 0.96x [0.83, 1.06] | 1.01x [0.72, 1.27] | 0.96x [0.90, 1.00] |
| MiMo-V2.6-Pro-RL (desc_lib) | 80 | 85% | 0% | 0.66 | 92% | 1.97x [1.69, 2.30] | 1.06x [0.89, 1.28] | 1.56x [0.70, 3.92] | 1.22x [0.95, 1.57] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | 16 | 50% | 0% | 0.45 | 75% | 0.73x [0.37, 1.40] | 0.96x [0.96, 0.97] | 1.36x [0.88, 2.26] | 0.97x [0.93, 1.00] |
| Qwen3.8-27B@reasoning-none (desc_lib) | 3 | 0% | 0% | 0.10 | 67% | 0.03x [0.00, 0.57] | 0.82x [0.82, 0.82] | 0.82x [0.82, 0.82] | 0.97x [0.97, 0.97] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | 38 | 0% | 0% | 0.07 | 21% | 0.02x [0.00, 0.49] | 0.26x [0.05, 0.68] | 0.51x [0.51, 0.51] | 0.82x [0.61, 1.06] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | 52 | 0% | 0% | 0.04 | 12% | 0.02x [0.00, 0.42] | 0.18x [0.02, 0.62] | 0.43x [0.43, 0.43] | 0.73x [0.53, 1.01] |
| claude-haiku-5-5@thinking-on (desc_lib) | 80 | 0% | 0% | 0.14 | 28% | 0.41x [0.05, 1.36] | 0.65x [0.33, 0.97] | 1.10x [0.70, 1.95] | 0.97x [0.94, 0.99] |
| claude-opus-5-5@thinking-on (desc_lib) | 80 | 34% | 0% | 0.30 | 46% | 2.06x [1.64, 2.38] | 0.92x [0.84, 1.09] | 1.52x [0.82, 3.21] | 1.04x [0.99, 1.10] |
| claude-opus-5@thinking-off (desc_lib) | 77 | 86% | 10% | 0.57 | 90% | 2.11x [1.79, 2.48] | 1.10x [1.04, 1.16] | 1.57x [0.62, 3.89] | 0.89x [0.66, 1.05] |
| claude-opus-5@thinking-on (desc_lib) | 80 | 100% | 0% | 0.69 | 100% | 2.82x [2.43, 3.38] | - | 1.73x [0.63, 4.85] | - |
| claude-sonnet-5-5@thinking-on (desc_lib) | 80 | 12% | 0% | 0.36 | 49% | 0.60x [0.23, 1.10] | 0.92x [0.78, 1.10] | 1.14x [0.92, 1.34] | 1.11x [0.99, 1.30] |
| claude-sonnet-5@thinking-off (desc_lib) | 67 | 34% | 7% | 0.22 | 46% | 0.28x [0.08, 0.82] | 0.49x [0.19, 0.82] | 1.16x [0.97, 1.55] | 0.94x [0.83, 1.08] |
| claude-sonnet-5@thinking-on (desc_lib) | 80 | 4% | 0% | 0.14 | 30% | 0.18x [0.01, 0.69] | 0.54x [0.25, 0.84] | 1.39x [0.82, 2.77] | 1.01x [0.88, 1.20] |

## Speedup by packed share (all LLM code, kernels with floating-point vector work)

| packed share | programs | geomean speedup small | geomean speedup large |
|---|---|---|---|
| 0 | 416 | 0.51x [0.24, 0.86] | 0.87x [0.66, 1.03] |
| 0-0.5 | 176 | 0.45x [0.05, 2.04] | 1.18x [0.66, 2.41] |
| 0.5-0.99 | 252 | 1.73x [1.28, 2.33] | 1.73x [0.97, 3.79] |
| 1 | 126 | 1.08x [1.08, 1.08] | 0.53x [0.53, 0.53] |

## Hardware counters: where the speedup over gcc-O2-v3 comes from

speedup = instruction factor x IPC factor x clock factor, with instruction factor = gcc instructions / LLM instructions (> 1: fewer instructions) and IPC factor = LLM instructions per cycle / gcc's. The clock factor should be 1; it checks that the time-based speedup matches the cycle-based one. Misses are LLM / gcc per call ((x + 1) / (gcc + 1)); > 1 means more misses. User-mode counts, median over the samples of one process.

| model (run) | size | programs | speedup [95% CI] | instruction factor [95% CI] | IPC factor [95% CI] | clock factor | L1D misses | L2 misses | branch misses | of the > 2x slower: > 2x the instructions |
|---|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 25 | 0.26x [0.04, 0.68] | 0.26x [0.06, 0.56] | 1.02x [0.72, 1.33] | 0.989 | 2.09x | 1.60x | 3.94x | 100% of 3 |
| DeepSeek-V4-Flash (desc_lib) | large | 23 | 0.88x [0.66, 1.23] | 0.55x [0.50, 0.61] | 1.61x [1.22, 2.00] | 1.001 | 0.94x | 0.75x | 1.44x | 100% of 1 |
| GLM-5.3-Flash (desc_lib) | small | 69 | 0.90x [0.44, 1.38] | 1.05x [0.57, 1.68] | 0.86x [0.66, 1.16] | 0.997 | 1.69x | 1.36x | 1.03x | 30% of 10 |
| GLM-5.3-Flash (desc_lib) | large | 66 | 1.17x [0.71, 1.83] | 1.62x [1.29, 2.06] | 0.72x [0.43, 1.05] | 0.999 | 1.17x | 1.32x | 0.94x | 0% of 4 |
| Kimi-K3 (desc_lib) | small | 63 | 1.65x [1.27, 2.16] | 1.88x [1.47, 2.41] | 0.88x [0.78, 0.97] | 1.000 | 1.22x | 0.93x | 0.90x | 0% of 3 |
| Kimi-K3 (desc_lib) | large | 63 | 1.19x [0.72, 1.90] | 2.16x [1.61, 2.89] | 0.56x [0.33, 1.03] | 0.998 | 1.20x | 1.51x | 0.54x | 0% of 8 |
| Kimi-K3.1-Pro (desc_lib) | small | 80 | 1.07x [0.89, 1.30] | 1.05x [0.95, 1.19] | 1.02x [0.91, 1.22] | 1.001 | 1.28x | 1.20x | 1.80x | 50% of 2 |
| Kimi-K3.1-Pro (desc_lib) | large | 79 | 1.00x [0.83, 1.19] | 1.16x [0.99, 1.36] | 0.87x [0.62, 1.05] | 0.998 | 1.05x | 0.98x | 1.15x | - of 0 |
| MiMo-V2.6-Pro-RL (desc_lib) | small | 80 | 1.87x [1.66, 2.08] | 2.10x [1.93, 2.36] | 0.89x [0.74, 1.07] | 0.999 | 1.02x | 1.01x | 0.72x | 20% of 5 |
| MiMo-V2.6-Pro-RL (desc_lib) | large | 79 | 1.45x [0.70, 3.17] | 2.80x [2.43, 3.11] | 0.52x [0.23, 1.09] | 0.998 | 1.17x | 1.69x | 0.39x | 0% of 11 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | small | 16 | 0.88x [0.55, 1.40] | 1.11x [0.63, 1.94] | 0.80x [0.48, 1.26] | 0.999 | 1.50x | 1.18x | 1.02x | 33% of 3 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | large | 14 | 1.29x [0.92, 1.82] | 1.50x [0.98, 2.31] | 0.87x [0.68, 1.09] | 0.997 | 1.04x | 1.32x | 1.35x | - of 0 |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 3 | 0.03x [0.00, 0.68] | 0.03x [0.00, 0.46] | 1.06x [0.75, 1.50] | 0.985 | 19.31x | 14.83x | 52.74x | 100% of 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 2 | 0.89x [0.89, 0.89] | 0.45x [0.45, 0.45] | 2.00x [2.00, 2.00] | 1.000 | 0.99x | 0.83x | 0.99x | - of 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 38 | 0.22x [0.04, 0.60] | 0.21x [0.05, 0.45] | 1.08x [0.74, 1.44] | 0.991 | 2.20x | 2.55x | 3.57x | 92% of 13 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 33 | 0.74x [0.53, 1.02] | 0.46x [0.40, 0.56] | 1.61x [1.27, 2.05] | 1.002 | 0.96x | 0.69x | 1.14x | 100% of 7 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 51 | 0.17x [0.02, 0.62] | 0.18x [0.03, 0.48] | 0.99x [0.63, 1.39] | 0.991 | 2.79x | 2.45x | 5.16x | 92% of 24 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 42 | 0.72x [0.52, 1.01] | 0.48x [0.41, 0.58] | 1.50x [1.19, 1.89] | 1.001 | 0.96x | 0.68x | 1.55x | 91% of 11 |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 80 | 0.63x [0.29, 0.97] | 0.58x [0.30, 0.85] | 1.09x [0.98, 1.28] | 0.997 | 1.74x | 1.18x | 2.28x | 100% of 5 |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 75 | 0.98x [0.93, 1.02] | 0.84x [0.75, 0.93] | 1.17x [1.01, 1.33] | 1.002 | 1.00x | 0.87x | 1.30x | - of 0 |
| claude-opus-5-5@thinking-on (desc_lib) | small | 80 | 1.33x [1.12, 1.85] | 1.34x [0.97, 2.09] | 1.00x [0.89, 1.16] | 1.000 | 0.94x | 0.94x | 0.84x | - of 0 |
| claude-opus-5-5@thinking-on (desc_lib) | large | 80 | 1.31x [0.98, 1.80] | 1.41x [0.98, 2.35] | 0.93x [0.72, 1.18] | 1.002 | 1.03x | 1.13x | 1.19x | 0% of 2 |
| claude-opus-5@thinking-off (desc_lib) | small | 77 | 1.94x [1.77, 2.27] | 2.26x [1.73, 2.64] | 0.86x [0.67, 1.10] | 1.002 | 1.10x | 1.02x | 0.68x | 0% of 3 |
| claude-opus-5@thinking-off (desc_lib) | large | 77 | 1.48x [0.63, 3.47] | 2.77x [2.05, 3.60] | 0.53x [0.23, 0.96] | 1.002 | 1.13x | 1.66x | 0.71x | 0% of 15 |
| claude-opus-5@thinking-on (desc_lib) | small | 80 | 2.82x [2.43, 3.38] | 3.03x [2.58, 3.55] | 0.93x [0.79, 1.09] | 1.004 | 1.08x | 0.95x | 0.62x | - of 0 |
| claude-opus-5@thinking-on (desc_lib) | large | 80 | 1.73x [0.63, 4.85] | 3.88x [3.25, 4.83] | 0.44x [0.17, 1.00] | 1.002 | 1.16x | 1.76x | 0.34x | 0% of 17 |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 80 | 0.66x [0.35, 1.01] | 0.72x [0.36, 1.21] | 0.93x [0.71, 1.20] | 0.996 | 1.85x | 1.20x | 1.84x | 56% of 9 |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 75 | 1.06x [0.98, 1.15] | 1.06x [0.85, 1.33] | 0.99x [0.81, 1.22] | 1.002 | 0.99x | 0.94x | 1.24x | - of 0 |
| claude-sonnet-5@thinking-off (desc_lib) | small | 67 | 0.41x [0.16, 0.81] | 0.54x [0.19, 1.12] | 0.77x [0.44, 1.26] | 0.993 | 1.92x | 1.58x | 1.87x | 29% of 21 |
| claude-sonnet-5@thinking-off (desc_lib) | large | 60 | 1.07x [0.96, 1.14] | 0.90x [0.68, 1.25] | 1.19x [0.88, 1.49] | 1.001 | 0.95x | 0.92x | 1.20x | - of 0 |
| claude-sonnet-5@thinking-on (desc_lib) | small | 80 | 0.51x [0.24, 0.80] | 0.48x [0.24, 0.71] | 1.09x [0.94, 1.27] | 0.992 | 1.88x | 1.17x | 2.15x | 86% of 7 |
| claude-sonnet-5@thinking-on (desc_lib) | large | 74 | 0.97x [0.85, 1.11] | 0.69x [0.63, 0.75] | 1.41x [1.20, 1.56] | 1.001 | 0.95x | 0.75x | 1.43x | - of 0 |

## Appendix: per kernel and model (geomean speedup, [min, max])

**small**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_lib) | GLM-5.3-Flash (desc_lib) | Kimi-K3 (desc_lib) | Kimi-K3.1-Pro (desc_lib) | MiMo-V2.6-Pro-RL (desc_lib) | NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | Qwen3.8-27B@reasoning-none (desc_lib) | claude-haiku-4-5-20251001@thinking-off (desc_lib) | claude-haiku-4-5-20251001@thinking-on (desc_lib) | claude-haiku-5-5@thinking-on (desc_lib) | claude-opus-5-5@thinking-on (desc_lib) | claude-opus-5@thinking-off (desc_lib) | claude-opus-5@thinking-on (desc_lib) | claude-sonnet-5-5@thinking-on (desc_lib) | claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| 3mm | 0.703 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| atax | 20.9 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| axpy | 3.26 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| bicg | 52 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| cg | 0.553 ms | - | 1.46 [0.76, 2.85] n=16 | 2.10 [1.75, 2.42] n=3 | 1.39 [0.83, 3.32] n=20 | 2.10 [0.39, 3.86] n=20 | 1.43 [1.43, 1.43] n=1 | - | 0.51 [0.36, 0.75] n=3 | 0.55 [0.21, 0.83] n=8 | 1.01 [0.81, 1.20] n=20 | 1.13 [0.96, 2.34] n=20 | 1.86 [0.93, 3.23] n=18 | 2.83 [1.61, 4.26] n=20 | 1.10 [0.91, 1.26] n=20 | 0.99 [0.77, 1.59] n=14 | 0.84 [0.68, 1.10] n=20 |
| cholesky | 95.6 us | 0.68 [0.24, 1.00] n=11 | 1.21 [0.09, 2.74] n=20 | 1.28 [0.70, 2.70] n=20 | 0.83 [0.68, 0.97] n=20 | 2.05 [0.13, 3.39] n=20 | 0.71 [0.22, 1.70] n=3 | 0.68 [0.57, 0.82] n=2 | 0.63 [0.36, 0.73] n=18 | 0.69 [0.51, 0.92] n=18 | 0.85 [0.65, 1.36] n=20 | 1.16 [0.83, 2.56] n=20 | 2.45 [1.16, 4.63] n=20 | 3.67 [1.91, 5.58] n=20 | 0.78 [0.65, 0.87] n=20 | 0.61 [0.13, 2.30] n=19 | 0.75 [0.50, 0.94] n=20 |
| dot | 7.44 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| fft | 75 us | 0.04 [0.00, 0.69] n=5 | 0.31 [0.00, 2.65] n=15 | 1.26 [0.30, 2.54] n=20 | 0.95 [0.00, 1.78] n=20 | 1.55 [0.00, 2.90] n=20 | 0.43 [0.00, 1.20] n=7 | 0.00 [0.00, 0.00] n=1 | 0.01 [0.00, 0.62] n=9 | 0.01 [0.00, 0.59] n=13 | 0.20 [0.00, 1.22] n=20 | 1.10 [0.52, 1.90] n=20 | 1.79 [0.07, 3.08] n=20 | 2.64 [2.43, 3.13] n=20 | 0.26 [0.00, 1.49] n=20 | 0.10 [0.00, 0.97] n=16 | 0.16 [0.00, 1.08] n=20 |
| gemm | 0.479 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemver | 37.8 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gesummv | 29.9 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| heat3d | 0.342 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| histogram | 7.23 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi1d | 0.501 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi2d | 0.264 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lower_bound | 0.365 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lu | 0.165 ms | 0.61 [0.51, 0.77] n=9 | 1.15 [0.21, 2.45] n=18 | 2.22 [1.86, 2.59] n=20 | 1.22 [0.48, 2.24] n=20 | 1.84 [0.33, 2.69] n=20 | 1.37 [0.19, 2.35] n=5 | - | 0.51 [0.43, 0.74] n=8 | 0.45 [0.33, 0.54] n=12 | 0.90 [0.75, 1.47] n=20 | 2.18 [1.77, 2.42] n=20 | 1.74 [0.33, 2.63] n=19 | 2.31 [1.95, 2.58] n=20 | 0.87 [0.32, 2.16] n=20 | 0.45 [0.31, 1.07] n=18 | 0.69 [0.32, 1.74] n=20 |
| mvt | 23.6 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_faceflux | 0.889 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_flattening | 15.7 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| nrm2 | 14.9 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| popcount | 5.4 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| prefix_sum | 3.4 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| scal | 5.61 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| sort8 | 0.103 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_cfldt | 17.8 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_faceflux | 0.791 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_flattening | 50.6 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_riemann | 0.102 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_rkupdate | 47.1 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_shockdetect | 53.1 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_weno | 0.586 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spmv | 7.11 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| syrk | 0.192 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmm | 0.388 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmv | 8.93 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |

**large**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_lib) | GLM-5.3-Flash (desc_lib) | Kimi-K3 (desc_lib) | Kimi-K3.1-Pro (desc_lib) | MiMo-V2.6-Pro-RL (desc_lib) | NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | Qwen3.8-27B@reasoning-none (desc_lib) | claude-haiku-4-5-20251001@thinking-off (desc_lib) | claude-haiku-4-5-20251001@thinking-on (desc_lib) | claude-haiku-5-5@thinking-on (desc_lib) | claude-opus-5-5@thinking-on (desc_lib) | claude-opus-5@thinking-off (desc_lib) | claude-opus-5@thinking-on (desc_lib) | claude-sonnet-5-5@thinking-on (desc_lib) | claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| 3mm | 1.12e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| atax | 23.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| axpy | 12.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| bicg | 64.7 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| cg | 335 ms | - | 1.12 [0.73, 2.07] n=16 | 1.04 [0.84, 1.48] n=3 | 1.05 [0.85, 1.69] n=20 | 1.20 [0.85, 2.08] n=20 | 1.04 [1.04, 1.04] n=1 | - | 0.53 [0.38, 0.81] n=3 | 0.58 [0.22, 0.84] n=8 | 0.99 [0.82, 1.14] n=20 | 1.09 [0.93, 1.21] n=20 | 1.34 [0.93, 1.74] n=18 | 1.52 [1.26, 2.02] n=20 | 1.09 [0.94, 1.34] n=20 | 0.90 [0.78, 1.19] n=14 | 0.88 [0.68, 1.24] n=20 |
| cholesky | 154 ms | 0.85 [0.27, 1.00] n=11 | 1.89 [0.97, 3.85] n=20 | 1.68 [0.98, 3.75] n=20 | 0.98 [0.98, 1.00] n=20 | 3.66 [0.98, 5.91] n=20 | 1.80 [1.00, 3.51] n=3 | 0.89 [0.82, 0.97] n=2 | 0.89 [0.48, 0.95] n=18 | 0.95 [0.91, 0.99] n=18 | 1.03 [0.98, 1.95] n=20 | 1.46 [0.98, 3.75] n=20 | 4.14 [1.05, 6.76] n=20 | 6.24 [5.12, 6.94] n=20 | 0.99 [0.98, 1.00] n=20 | 1.14 [0.96, 3.61] n=19 | 1.02 [0.89, 2.77] n=20 |
| dot | 16.7 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| fft | 95.2 ms | 1.23 [1.20, 1.26] n=3 | 0.53 [0.12, 1.27] n=12 | 0.54 [0.11, 1.27] n=20 | 0.77 [0.51, 1.44] n=19 | 0.49 [0.39, 0.89] n=19 | 0.81 [0.58, 1.51] n=5 | - | 1.17 [1.14, 1.22] n=4 | 1.07 [0.80, 1.20] n=4 | 0.90 [0.58, 1.31] n=15 | 0.87 [0.16, 1.32] n=20 | 0.43 [0.15, 1.14] n=20 | 0.41 [0.36, 0.50] n=20 | 0.96 [0.78, 1.31] n=15 | 1.14 [0.94, 1.28] n=9 | 1.20 [0.97, 1.34] n=14 |
| gemm | 490 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemver | 61.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gesummv | 36.5 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| heat3d | 103 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| histogram | 27.3 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi1d | 108 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi2d | 64.5 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lower_bound | 109 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lu | 184 ms | 0.66 [0.53, 0.84] n=9 | 1.65 [0.83, 2.15] n=18 | 2.16 [1.92, 2.86] n=20 | 1.27 [0.57, 2.14] n=20 | 2.07 [1.37, 2.37] n=20 | 1.84 [1.04, 2.25] n=5 | - | 0.54 [0.43, 0.81] n=8 | 0.47 [0.34, 0.57] n=12 | 0.99 [0.80, 1.43] n=20 | 2.13 [1.94, 2.33] n=20 | 2.04 [1.37, 2.42] n=19 | 2.28 [2.07, 2.90] n=20 | 1.20 [0.81, 2.09] n=20 | 1.12 [0.53, 1.41] n=18 | 0.82 [0.57, 2.02] n=20 |
| mvt | 43.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_faceflux | 233 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_flattening | 9.91 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| nrm2 | 31.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| popcount | 13.5 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| prefix_sum | 12.4 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| scal | 22 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| sort8 | 224 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_cfldt | 5.11 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_faceflux | 211 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_flattening | 17.7 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_riemann | 29.7 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_rkupdate | 12.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_shockdetect | 14.1 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_weno | 153 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spmv | 49.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| syrk | 505 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmm | 1.13e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmv | 8.71 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |

