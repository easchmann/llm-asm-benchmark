## Setup

| host | core | NUMA node | CPU | microcode | kernel | gcc | clang | THP | boost | governor |
|---|---|---|---|---|---|---|---|---|---|---|
| supercomp01a.r-ccs27.riken.jp | 20 | 1 | AMD EPYC 7302 16-Core Processor | 0x830107c | 6.12.0-211.74.1.el10_2.x86_64 | gcc (GCC) 14.3.1 20251022 (Red Hat 14.3.1-4) | clang version 21.1.8 (RESF 21.1.8-1.el10) | [always] madvise never | 1 | performance |

|  |  |
|---|---|
| sessions | 2 |
| timing processes | 2743 |
| answer measurements (final) | 1470 |
| measurements repeated because a neighbour core was busy | 8 |
| accepted although contended after 5 tries | 3 |
| metric | med over the samples of one process |
| gcc-O2-v3 repeated during the run: median / max deviation from its median | 0.15% / 12.88% (351 measurements) |

## Baselines: time of gcc-O2-v3 and speedup of the others over it

**small**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |
| 3mm | 0.703 ms | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |
| atax | 20.9 us | scalar | 1.00x | 1.41x | 1.41x | 0.93x | 1.00x |
| axpy | 3.26 us | scalar | 1.02x | 2.06x | 2.06x | 2.07x | 1.00x |
| bicg | 52 us | scalar | 1.18x | 1.00x | 1.00x | 1.01x | 1.00x |
| cg | 0.553 ms | scalar | 1.02x | 1.24x | 1.80x | 1.16x | 0.99x |
| cholesky | 95.6 us | scalar | 1.00x | 1.31x | 3.38x | 0.59x | 1.00x |
| dot | 7.44 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| fft | 75 us | vectorised | 0.90x | 1.18x | 0.84x | 1.08x | 0.91x |
| gemm | 0.479 ms | scalar | 0.82x | 4.69x | 4.69x | 4.39x | 0.99x |
| gemver | 37.8 us | scalar | 0.99x | 1.42x | 1.40x | 0.93x | 0.38x |
| gesummv | 29.9 us | scalar | 0.95x | 1.00x | 1.00x | 1.00x | 0.96x |
| heat3d | 0.342 ms | scalar | 0.83x | 2.10x | 2.14x | 2.20x | 0.85x |
| histogram | 7.22 us | scalar | 1.00x | 1.00x | 1.00x | 0.31x | 0.35x |
| jacobi1d | 0.501 ms | scalar | 1.00x | 4.03x | 6.66x | 3.98x | 1.00x |
| jacobi2d | 0.264 ms | scalar | 0.99x | 2.60x | 2.60x | 2.41x | 0.98x |
| lower_bound | 0.366 ms | scalar | 1.00x | 1.00x | 1.00x | 1.04x | 0.97x |
| lu | 0.165 ms | vectorised | 0.98x | 2.58x | 2.58x | 0.91x | 0.88x |
| mvt | 23.6 us | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 1.00x |
| ni_faceflux | 0.889 ms | vectorised | 0.77x | 1.87x | 2.53x | 2.29x | 0.89x |
| ni_flattening | 15.7 us | vectorised | 0.98x | 0.88x | 2.19x | 1.89x | 1.01x |
| nrm2 | 14.9 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| popcount | 5.39 us | scalar | 0.02x | 1.11x | 1.11x | 3.23x | 0.02x |
| prefix_sum | 3.4 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.81x |
| scal | 5.57 us | scalar | 0.98x | 3.75x | 3.75x | 3.67x | 0.99x |
| sort8 | 0.103 ms | scalar | 1.00x | 1.00x | 1.00x | 5.83x | 1.05x |
| spark_cfldt | 17.8 us | vectorised | 0.88x | 1.00x | 1.01x | 1.00x | 0.98x |
| spark_faceflux | 0.791 ms | vectorised | 0.74x | 1.88x | 2.20x | 2.21x | 0.90x |
| spark_flattening | 50.6 us | vectorised | 0.87x | 1.04x | 2.62x | 2.32x | 1.03x |
| spark_riemann | 0.102 ms | scalar | 0.95x | 1.07x | 1.18x | 1.26x | 0.97x |
| spark_rkupdate | 47.1 us | scalar | 0.93x | 1.49x | 1.53x | 1.81x | 1.07x |
| spark_shockdetect | 53.1 us | vectorised | 1.00x | 1.00x | 2.97x | 1.01x | 1.00x |
| spark_weno | 0.586 ms | vectorised | 0.79x | 2.26x | 2.72x | 0.82x | 0.84x |
| spmv | 7.09 us | scalar | 1.12x | 1.19x | 0.98x | 1.08x | 1.00x |
| syrk | 0.192 ms | scalar | 0.97x | 1.79x | 1.79x | 0.76x | 0.96x |
| trmm | 0.385 ms | scalar | 1.00x | 1.00x | 1.00x | 0.67x | 0.31x |
| trmv | 8.94 us | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |

**large**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 0.28x |
| 3mm | 1.12e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.29x |
| atax | 23.9 ms | scalar | 1.00x | 1.26x | 1.26x | 0.79x | 1.00x |
| axpy | 12.9 ms | scalar | 1.02x | 1.12x | 1.12x | 1.11x | 1.00x |
| bicg | 64.7 ms | scalar | 1.18x | 1.00x | 1.00x | 1.00x | 1.00x |
| cg | 335 ms | scalar | 0.99x | 1.02x | 1.18x | 0.93x | 1.00x |
| cholesky | 154 ms | scalar | 1.00x | 1.07x | 3.90x | 0.62x | 1.00x |
| dot | 16.8 ms | scalar | 1.01x | 1.00x | 1.50x | 0.61x | 1.01x |
| fft | 95.1 ms | vectorised | 1.30x | 0.50x | 0.88x | 0.92x | 1.19x |
| gemm | 491 ms | scalar | 0.78x | 3.25x | 3.25x | 3.46x | 1.00x |
| gemver | 61.9 ms | scalar | 0.99x | 1.14x | 1.14x | 0.89x | 0.48x |
| gesummv | 36.5 ms | scalar | 0.99x | 1.00x | 1.00x | 1.00x | 0.99x |
| heat3d | 103 ms | scalar | 0.82x | 1.98x | 2.02x | 1.98x | 0.82x |
| histogram | 27.2 ms | scalar | 1.00x | 1.00x | 1.00x | 0.98x | 0.99x |
| jacobi1d | 108 ms | scalar | 1.00x | 2.40x | 2.39x | 2.39x | 1.00x |
| jacobi2d | 64.5 ms | scalar | 1.00x | 1.48x | 1.48x | 1.47x | 0.99x |
| lower_bound | 111 ms | scalar | 1.00x | 1.00x | 1.00x | 0.88x | 1.07x |
| lu | 184 ms | vectorised | 1.00x | 2.36x | 2.36x | 0.97x | 1.00x |
| mvt | 43.8 ms | scalar | 1.00x | 1.00x | 1.00x | 0.72x | 1.00x |
| ni_faceflux | 233 ms | vectorised | 0.76x | 1.80x | 2.46x | 2.23x | 0.90x |
| ni_flattening | 9.93 ms | vectorised | 0.92x | 0.97x | 1.80x | 1.29x | 0.95x |
| nrm2 | 31.9 ms | scalar | 1.00x | 0.99x | 2.21x | 0.60x | 1.00x |
| popcount | 13.5 ms | scalar | 0.03x | 1.02x | 1.02x | 1.18x | 0.03x |
| prefix_sum | 12.3 ms | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| scal | 22 ms | scalar | 0.98x | 1.46x | 1.46x | 1.47x | 1.00x |
| sort8 | 223 ms | scalar | 1.00x | 1.00x | 1.00x | 1.94x | 1.04x |
| spark_cfldt | 5.11 ms | vectorised | 0.91x | 1.00x | 1.04x | 1.02x | 1.01x |
| spark_faceflux | 211 ms | vectorised | 0.75x | 1.82x | 2.18x | 2.17x | 0.92x |
| spark_flattening | 17.7 ms | vectorised | 0.90x | 1.02x | 2.12x | 1.66x | 0.99x |
| spark_riemann | 29.6 ms | scalar | 0.96x | 1.06x | 1.15x | 1.27x | 0.98x |
| spark_rkupdate | 12.8 ms | scalar | 0.94x | 1.43x | 1.44x | 1.42x | 1.07x |
| spark_shockdetect | 14.1 ms | vectorised | 0.99x | 1.01x | 2.74x | 1.00x | 0.99x |
| spark_weno | 153 ms | vectorised | 0.75x | 2.24x | 2.70x | 0.77x | 0.84x |
| spmv | 49.5 ms | scalar | 1.00x | 1.00x | 0.86x | 1.08x | 1.00x |
| syrk | 505 ms | scalar | 0.99x | 1.09x | 1.09x | 0.95x | 1.00x |
| trmm | 1.13e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.79x | 0.36x |
| trmv | 8.7 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.31x |

## Passing cells that are wrong, crash or time out at the benchmark sizes

| model (run) | passing cells | not ok at benchmark sizes | share | wrong | crash | timeout |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | 25 | 2 | 8% | 0 | 0 | 2 |
| GLM-5.3-Flash (desc_lib) | 64 | 1 | 2% | 0 | 0 | 1 |
| Kimi-K3 (desc_lib) | 17 | 0 | 0% | 0 | 0 | 0 |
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
| GLM-5.3-Flash (desc_lib) | fft | L1 | 2 | 1 | ok | timeout |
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
| GLM-5.3-Flash (desc_lib) | small | 56 | 1.63x [1.18, 2.39] | 82% | 91% | 2% |
| GLM-5.3-Flash (desc_lib) | large | 56 | 1.32x [0.69, 2.22] | 80% | 88% | 2% |
| Kimi-K3 (desc_lib) | small | 17 | 0.75x [0.42, 1.33] | 41% | 94% | 0% |
| Kimi-K3 (desc_lib) | large | 17 | 1.34x [0.99, 1.83] | 94% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 3 | 0.03x [0.00, 0.68] | 0% | 67% | 33% |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 3 | 0.89x [0.89, 0.89] | 0% | 67% | 33% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 38 | 0.22x [0.04, 0.60] | 0% | 66% | 13% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 38 | 0.74x [0.53, 1.02] | 11% | 68% | 13% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 52 | 0.17x [0.02, 0.62] | 0% | 52% | 17% |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 52 | 0.72x [0.52, 1.01] | 10% | 60% | 17% |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 80 | 0.63x [0.29, 0.97] | 32% | 94% | 6% |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 80 | 0.98x [0.92, 1.02] | 61% | 94% | 6% |
| claude-opus-5-5@thinking-on (desc_lib) | small | 80 | 1.33x [1.12, 1.85] | 64% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | large | 80 | 1.31x [0.97, 1.80] | 84% | 98% | 0% |
| claude-opus-5@thinking-off (desc_lib) | small | 77 | 1.94x [1.76, 2.27] | 95% | 96% | 1% |
| claude-opus-5@thinking-off (desc_lib) | large | 77 | 1.48x [0.63, 3.46] | 73% | 81% | 0% |
| claude-opus-5@thinking-on (desc_lib) | small | 80 | 2.82x [2.43, 3.38] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | large | 80 | 1.73x [0.63, 4.85] | 75% | 78% | 0% |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 80 | 0.66x [0.35, 1.01] | 46% | 89% | 6% |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 80 | 1.06x [0.97, 1.15] | 68% | 94% | 6% |
| claude-sonnet-5@thinking-off (desc_lib) | small | 67 | 0.41x [0.16, 0.81] | 10% | 69% | 7% |
| claude-sonnet-5@thinking-off (desc_lib) | large | 67 | 1.07x [0.96, 1.14] | 55% | 90% | 7% |
| claude-sonnet-5@thinking-on (desc_lib) | small | 80 | 0.51x [0.24, 0.80] | 6% | 91% | 6% |
| claude-sonnet-5@thinking-on (desc_lib) | large | 80 | 0.97x [0.85, 1.11] | 36% | 92% | 6% |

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
| GLM-5.3-Flash (desc_lib) | L0 | small | 15 | 1.50x [1.11, 2.12] | 73% | 87% | 0% |
| GLM-5.3-Flash (desc_lib) | L0 | large | 15 | 1.18x [0.71, 1.63] | 87% | 93% | 0% |
| GLM-5.3-Flash (desc_lib) | L1 | small | 13 | 1.14x [0.36, 2.45] | 69% | 85% | 8% |
| GLM-5.3-Flash (desc_lib) | L1 | large | 13 | 1.12x [0.49, 2.40] | 77% | 77% | 8% |
| GLM-5.3-Flash (desc_lib) | L2 | small | 13 | 2.35x [2.04, 2.75] | 100% | 100% | 0% |
| GLM-5.3-Flash (desc_lib) | L2 | large | 13 | 1.43x [0.64, 2.69] | 77% | 77% | 0% |
| GLM-5.3-Flash (desc_lib) | L3 | small | 15 | 1.94x [1.41, 2.83] | 87% | 93% | 0% |
| GLM-5.3-Flash (desc_lib) | L3 | large | 15 | 1.52x [0.88, 2.64] | 80% | 100% | 0% |
| Kimi-K3 (desc_lib) | L0 | small | 6 | 0.59x [0.42, 0.82] | 0% | 83% | 0% |
| Kimi-K3 (desc_lib) | L0 | large | 6 | 0.99x [0.99, 0.99] | 83% | 100% | 0% |
| Kimi-K3 (desc_lib) | L1 | small | 4 | 2.43x [2.43, 2.43] | 100% | 100% | 0% |
| Kimi-K3 (desc_lib) | L1 | large | 4 | 3.68x [3.68, 3.68] | 100% | 100% | 0% |
| Kimi-K3 (desc_lib) | L2 | small | 4 | 1.30x [1.30, 1.30] | 50% | 100% | 0% |
| Kimi-K3 (desc_lib) | L2 | large | 4 | 1.90x [1.90, 1.90] | 100% | 100% | 0% |
| Kimi-K3 (desc_lib) | L3 | small | 3 | 1.15x [1.15, 1.15] | 33% | 100% | 0% |
| Kimi-K3 (desc_lib) | L3 | large | 3 | 1.55x [1.55, 1.55] | 100% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L0 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L0 | large | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L1 | small | 2 | 0.03x [0.00, 0.57] | 0% | 50% | 50% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L1 | large | 2 | 0.82x [0.82, 0.82] | 0% | 50% | 50% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L2 | small | 1 | 0.82x [0.82, 0.82] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L2 | large | 1 | 0.97x [0.97, 0.97] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_lib) | L3 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_lib) | L3 | large | 0 | - | - | - | - |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L0 | small | 9 | 0.56x [0.47, 0.69] | 0% | 56% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | L0 | large | 9 | 0.75x [0.52, 1.03] | 33% | 67% | 0% |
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
| claude-opus-5-5@thinking-on (desc_lib) | L2 | small | 20 | 1.42x [1.07, 1.89] | 70% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L2 | large | 20 | 1.54x [1.09, 2.16] | 95% | 95% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L3 | small | 20 | 1.54x [1.24, 1.97] | 80% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_lib) | L3 | large | 20 | 1.47x [1.01, 2.16] | 80% | 100% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L0 | small | 19 | 1.67x [1.40, 2.03] | 89% | 95% | 5% |
| claude-opus-5@thinking-off (desc_lib) | L0 | large | 19 | 1.18x [0.50, 2.38] | 63% | 74% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L1 | small | 20 | 1.98x [1.54, 2.55] | 95% | 95% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L1 | large | 20 | 1.51x [0.72, 3.37] | 80% | 85% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L2 | small | 19 | 2.19x [1.72, 2.83] | 95% | 95% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L2 | large | 19 | 1.56x [0.59, 4.35] | 74% | 74% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L3 | small | 19 | 2.00x [1.69, 2.36] | 100% | 100% | 0% |
| claude-opus-5@thinking-off (desc_lib) | L3 | large | 19 | 1.75x [0.75, 4.14] | 74% | 89% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L0 | small | 20 | 2.85x [2.26, 4.13] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L0 | large | 20 | 1.72x [0.62, 5.22] | 75% | 75% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L1 | small | 20 | 3.04x [2.55, 3.73] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L1 | large | 20 | 1.80x [0.66, 4.98] | 75% | 80% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L2 | small | 20 | 2.98x [2.52, 3.55] | 100% | 100% | 0% |
| claude-opus-5@thinking-on (desc_lib) | L2 | large | 20 | 1.74x [0.63, 4.82] | 75% | 75% | 0% |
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
| claude-sonnet-5@thinking-off (desc_lib) | L0 | large | 19 | 1.11x [0.96, 1.28] | 79% | 100% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L1 | small | 16 | 0.14x [0.01, 0.80] | 6% | 38% | 31% |
| claude-sonnet-5@thinking-off (desc_lib) | L1 | large | 16 | 1.15x [0.82, 1.45] | 56% | 69% | 31% |
| claude-sonnet-5@thinking-off (desc_lib) | L2 | small | 16 | 0.62x [0.42, 0.88] | 6% | 75% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L2 | large | 16 | 0.99x [0.90, 1.10] | 44% | 88% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L3 | small | 16 | 0.74x [0.61, 0.87] | 12% | 88% | 0% |
| claude-sonnet-5@thinking-off (desc_lib) | L3 | large | 16 | 0.97x [0.91, 1.05] | 38% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L0 | small | 20 | 0.75x [0.68, 0.83] | 10% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L0 | large | 20 | 1.04x [0.90, 1.21] | 55% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L1 | small | 20 | 0.17x [0.01, 0.89] | 10% | 75% | 25% |
| claude-sonnet-5@thinking-on (desc_lib) | L1 | large | 20 | 0.89x [0.76, 0.98] | 25% | 75% | 25% |
| claude-sonnet-5@thinking-on (desc_lib) | L2 | small | 20 | 0.76x [0.71, 0.82] | 5% | 100% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L2 | large | 20 | 0.90x [0.77, 1.03] | 30% | 95% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L3 | small | 20 | 0.70x [0.66, 0.76] | 0% | 90% | 0% |
| claude-sonnet-5@thinking-on (desc_lib) | L3 | large | 20 | 0.97x [0.86, 1.16] | 35% | 100% | 0% |

## Speedup per kernel category (all models)

| category | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| library | small | 735 | 0.79x [0.39, 1.19] | 45% | 87% | 5% |
| library | large | 735 | 1.11x [0.84, 1.46] | 58% | 86% | 5% |

## LLM asm vs other code: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster. Kernels where both sides have timed code.

| asm model (run) | size | vs same model's C (gcc O2 v3) | vs hand.S | vs gcc O3 native | vs gcc O3 native fast-math | vs clang O3 native |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | - | 0.28x [0.05, 0.69] | 0.16x [0.04, 0.52] | 0.13x [0.05, 0.24] | 0.31x [0.04, 1.14] |
| DeepSeek-V4-Flash (desc_lib) | large | - | 0.83x [0.66, 1.03] | 0.82x [0.28, 2.46] | 0.44x [0.22, 1.39] | 1.08x [0.68, 1.37] |
| GLM-5.3-Flash (desc_lib) | small | - | 1.73x [1.26, 2.49] | 1.10x [0.67, 1.82] | 0.86x [0.52, 1.40] | 1.80x [1.21, 2.69] |
| GLM-5.3-Flash (desc_lib) | large | - | 1.26x [0.60, 2.22] | 1.24x [0.89, 1.80] | 0.75x [0.58, 0.99] | 1.56x [0.74, 3.21] |
| Kimi-K3 (desc_lib) | small | - | 0.79x [0.47, 1.32] | 0.60x [0.36, 1.01] | 0.45x [0.39, 0.51] | 0.94x [0.39, 2.24] |
| Kimi-K3 (desc_lib) | large | - | 1.23x [0.83, 1.82] | 1.84x [1.71, 1.99] | 0.73x [0.47, 1.13] | 1.78x [1.08, 2.95] |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | - | 0.03x [0.00, 0.68] | 0.02x [0.00, 0.52] | 0.02x [0.00, 0.20] | 0.04x [0.00, 1.16] |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | - | 0.89x [0.89, 0.89] | 0.84x [0.84, 0.84] | 0.23x [0.23, 0.23] | 1.45x [1.45, 1.45] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | - | 0.23x [0.04, 0.62] | 0.15x [0.03, 0.44] | 0.12x [0.03, 0.25] | 0.24x [0.03, 0.91] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | - | 0.71x [0.53, 0.93] | 0.69x [0.31, 1.61] | 0.42x [0.23, 0.85] | 0.87x [0.56, 1.35] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | - | 0.19x [0.02, 0.63] | 0.12x [0.01, 0.48] | 0.09x [0.02, 0.26] | 0.19x [0.02, 0.93] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | - | 0.69x [0.52, 0.92] | 0.68x [0.29, 1.54] | 0.41x [0.22, 0.81] | 0.85x [0.54, 1.34] |
| claude-haiku-5-5@thinking-on (desc_lib) | small | - | 0.66x [0.32, 1.02] | 0.42x [0.24, 0.73] | 0.33x [0.25, 0.46] | 0.69x [0.28, 1.31] |
| claude-haiku-5-5@thinking-on (desc_lib) | large | - | 0.94x [0.81, 1.01] | 0.92x [0.52, 1.55] | 0.56x [0.30, 0.93] | 1.15x [1.00, 1.47] |
| claude-opus-5-5@thinking-on (desc_lib) | small | - | 1.41x [1.15, 2.04] | 0.89x [0.86, 0.92] | 0.70x [0.43, 1.10] | 1.47x [1.00, 2.16] |
| claude-opus-5-5@thinking-on (desc_lib) | large | - | 1.25x [0.87, 1.80] | 1.23x [0.98, 1.55] | 0.75x [0.47, 0.97] | 1.55x [1.05, 2.32] |
| claude-opus-5@thinking-off (desc_lib) | small | - | 2.06x [1.90, 2.32] | 1.30x [0.83, 1.77] | 1.02x [0.70, 1.63] | 2.14x [1.63, 3.42] |
| claude-opus-5@thinking-off (desc_lib) | large | - | 1.42x [0.56, 3.46] | 1.39x [0.86, 2.66] | 0.84x [0.59, 1.09] | 1.75x [0.68, 5.01] |
| claude-opus-5@thinking-on (desc_lib) | small | - | 2.99x [2.69, 3.44] | 1.89x [1.13, 2.65] | 1.48x [0.99, 2.42] | 3.12x [2.45, 4.96] |
| claude-opus-5@thinking-on (desc_lib) | large | - | 1.65x [0.56, 4.84] | 1.62x [0.90, 3.72] | 0.98x [0.60, 1.43] | 2.04x [0.68, 7.01] |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | - | 0.70x [0.39, 1.05] | 0.45x [0.27, 0.73] | 0.35x [0.25, 0.52] | 0.73x [0.34, 1.22] |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | - | 1.01x [0.87, 1.15] | 0.99x [0.61, 1.61] | 0.60x [0.30, 1.00] | 1.25x [1.09, 1.50] |
| claude-sonnet-5@thinking-off (desc_lib) | small | - | 0.43x [0.17, 0.84] | 0.27x [0.12, 0.61] | 0.21x [0.14, 0.41] | 0.45x [0.17, 0.94] |
| claude-sonnet-5@thinking-off (desc_lib) | large | - | 1.02x [0.93, 1.13] | 1.01x [0.58, 1.81] | 0.61x [0.33, 1.01] | 1.26x [1.03, 1.64] |
| claude-sonnet-5@thinking-on (desc_lib) | small | - | 0.54x [0.26, 0.82] | 0.34x [0.19, 0.62] | 0.27x [0.21, 0.39] | 0.57x [0.22, 1.11] |
| claude-sonnet-5@thinking-on (desc_lib) | large | - | 0.93x [0.85, 1.01] | 0.91x [0.45, 1.86] | 0.55x [0.28, 1.00] | 1.14x [0.89, 1.47] |

## Fortran baselines: speedup over gcc-O2-v3

The original Flash-X routines (Spark; NewImpl where it agrees with Spark) built with FFLAGS_OPT and called through hydro/fortran_shim.c. fortran-spark and fortran-ni keep the Flash-X arrays between calls and copy the read-only pencil into them once (in/out state on every call); the -asis variants are the verification wrappers, which allocate the arrays and copy the pencil on every call. Values < 1: slower than gcc on ref.c.

**small**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 0.889 ms | - | 0.73x | - | 0.53x |
| ni_flattening | 15.7 us | - | 1.14x | - | 0.43x |
| spark_cfldt | 17.8 us | 0.87x | 0.43x | 0.46x | 0.26x |
| spark_faceflux | 0.791 ms | 0.41x | - | 0.30x | - |
| spark_flattening | 50.6 us | 1.30x | - | 0.87x | - |
| spark_riemann | 0.102 ms | 0.43x | 0.51x | 0.11x | 0.24x |
| spark_rkupdate | 47.1 us | 0.20x | 0.25x | 0.08x | 0.09x |
| spark_shockdetect | 53.1 us | 1.30x | 0.48x | 0.91x | 0.38x |
| spark_weno | 0.586 ms | 0.31x | 0.41x | 0.23x | 0.35x |

**large**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 233 ms | - | 0.73x | - | 0.64x |
| ni_flattening | 9.93 ms | - | 1.34x | - | 0.45x |
| spark_cfldt | 5.11 ms | 0.69x | 0.43x | 0.17x | 0.17x |
| spark_faceflux | 211 ms | 0.42x | - | 0.37x | - |
| spark_flattening | 17.7 ms | 1.32x | - | 0.52x | - |
| spark_riemann | 29.6 ms | 0.42x | 0.53x | 0.22x | 0.35x |
| spark_rkupdate | 12.8 ms | 0.09x | 0.24x | 0.06x | 0.15x |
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
| 2mm | 0.466 ms | 13.35x | - |
| 3mm | 0.703 ms | 12.99x | - |
| atax | 20.9 us | 6.69x | - |
| axpy | 3.26 us | 2.07x | - |
| bicg | 52 us | 16.53x | - |
| cholesky | 95.6 us | 3.74x | - |
| dot | 7.44 us | 5.92x | - |
| fft | 75 us | - | 6.31x |
| gemm | 0.479 ms | 11.24x | - |
| gemver | 37.8 us | 4.51x | - |
| gesummv | 29.9 us | 15.80x | - |
| lu | 0.165 ms | 2.63x | - |
| mvt | 23.6 us | 8.32x | - |
| nrm2 | 14.9 us | 1.50x | - |
| scal | 5.57 us | 3.66x | - |
| syrk | 0.192 ms | 7.30x | - |
| trmm | 0.385 ms | 9.48x | - |
| trmv | 8.94 us | 2.83x | - |

**large**

| kernel | gcc-O2-v3 | openblas | fftw |
|---|---|---|---|
| 2mm | 1.07e+03 ms | 21.57x | - |
| 3mm | 1.12e+03 ms | 21.53x | - |
| atax | 23.9 ms | 2.16x | - |
| axpy | 12.9 ms | 1.13x | - |
| bicg | 64.7 ms | 5.86x | - |
| cholesky | 154 ms | 15.06x | - |
| dot | 16.8 ms | 1.38x | - |
| fft | 95.1 ms | - | 6.29x |
| gemm | 491 ms | 11.35x | - |
| gemver | 61.9 ms | 2.49x | - |
| gesummv | 36.5 ms | 6.17x | - |
| lu | 184 ms | 8.64x | - |
| mvt | 43.8 ms | 4.18x | - |
| nrm2 | 31.9 ms | 1.46x | - |
| scal | 22 ms | 1.52x | - |
| syrk | 505 ms | 13.12x | - |
| trmm | 1.13e+03 ms | 25.02x | - |
| trmv | 8.7 ms | 2.92x | - |

## LLM asm vs the libraries: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster than the library. Kernels with a library baseline.

| asm model (run) | size | vs openblas | kernels | vs fftw | kernels |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 0.20x [0.18, 0.23] | 2 | 0.01x [0.01, 0.01] | 1 |
| DeepSeek-V4-Flash (desc_lib) | large | 0.07x [0.06, 0.08] | 2 | 0.19x [0.19, 0.19] | 1 |
| GLM-5.3-Flash (desc_lib) | small | 0.49x [0.46, 0.53] | 2 | 0.16x [0.16, 0.16] | 1 |
| GLM-5.3-Flash (desc_lib) | large | 0.18x [0.16, 0.22] | 2 | 0.08x [0.08, 0.08] | 1 |
| Kimi-K3 (desc_lib) | small | 0.35x [0.35, 0.35] | 1 | 0.07x [0.07, 0.07] | 1 |
| Kimi-K3 (desc_lib) | large | 0.12x [0.12, 0.12] | 1 | 0.16x [0.16, 0.16] | 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 0.18x [0.18, 0.18] | 1 | 0.00x [0.00, 0.00] | 1 |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 0.06x [0.06, 0.06] | 1 | - | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 0.18x [0.17, 0.20] | 2 | 0.00x [0.00, 0.00] | 1 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 0.06x [0.06, 0.06] | 2 | 0.19x [0.19, 0.19] | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 0.18x [0.17, 0.18] | 2 | 0.00x [0.00, 0.00] | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 0.06x [0.05, 0.06] | 2 | 0.17x [0.17, 0.17] | 1 |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 0.28x [0.23, 0.34] | 2 | 0.03x [0.03, 0.03] | 1 |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 0.09x [0.07, 0.11] | 2 | 0.14x [0.14, 0.14] | 1 |
| claude-opus-5-5@thinking-on (desc_lib) | small | 0.51x [0.31, 0.83] | 2 | 0.17x [0.17, 0.17] | 1 |
| claude-opus-5-5@thinking-on (desc_lib) | large | 0.15x [0.10, 0.25] | 2 | 0.14x [0.14, 0.14] | 1 |
| claude-opus-5@thinking-off (desc_lib) | small | 0.66x [0.66, 0.66] | 2 | 0.28x [0.28, 0.28] | 1 |
| claude-opus-5@thinking-off (desc_lib) | large | 0.25x [0.24, 0.27] | 2 | 0.07x [0.07, 0.07] | 1 |
| claude-opus-5@thinking-on (desc_lib) | small | 0.93x [0.88, 0.98] | 2 | 0.42x [0.42, 0.42] | 1 |
| claude-opus-5@thinking-on (desc_lib) | large | 0.33x [0.26, 0.41] | 2 | 0.07x [0.07, 0.07] | 1 |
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
| claude-opus-5@thinking-off (desc_lib) | claude-opus-5@thinking-on (desc_lib) | large | 80 | 77 | 1.17x [1.00, 1.40] | 78% | 78% | +0 pts [-10, +7] |
| claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) | small | 80 | 67 | 1.13x [0.89, 1.41] | 55% | 90% | +35 pts [+22, +55] |
| claude-sonnet-5@thinking-off (desc_lib) | claude-sonnet-5@thinking-on (desc_lib) | large | 80 | 59 | 0.90x [0.79, 1.02] | 75% | 92% | +18 pts [+6, +28] |

## First-try passes vs passes after repair (speed of the final passing code)

Ratio > 1: first-try code is faster. Kernels where a model has both kinds of passes.

| model (run) | size | first-try passes timed | repaired passes timed | kernels with both | geomean first try | geomean repaired | first / repaired |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_lib) | small | 10 | 15 | 2 | 0.59x [0.54, 0.65] | 0.27x [0.04, 0.71] | 0.86x [0.81, 0.92] |
| DeepSeek-V4-Flash (desc_lib) | large | 10 | 13 | 2 | 0.65x [0.55, 0.77] | 0.96x [0.76, 1.23] | 0.77x [0.73, 0.81] |
| GLM-5.3-Flash (desc_lib) | small | 28 | 28 | 4 | 1.83x [1.33, 2.62] | 1.64x [0.93, 2.53] | 1.11x [0.71, 1.99] |
| GLM-5.3-Flash (desc_lib) | large | 28 | 27 | 4 | 1.25x [0.61, 2.00] | 1.39x [0.74, 2.49] | 0.90x [0.75, 1.08] |
| Kimi-K3 (desc_lib) | small | 14 | 3 | 1 | 0.74x [0.42, 1.29] | 1.49x [1.49, 1.49] | 0.87x [0.87, 0.87] |
| Kimi-K3 (desc_lib) | large | 14 | 3 | 1 | 1.30x [0.99, 1.71] | 2.35x [2.35, 2.35] | 0.73x [0.73, 0.73] |
| Qwen3.8-27B@reasoning-none (desc_lib) | small | 1 | 2 | 1 | 0.57x [0.57, 0.57] | 0.03x [0.00, 0.82] | 0.70x [0.70, 0.70] |
| Qwen3.8-27B@reasoning-none (desc_lib) | large | 1 | 1 | 1 | 0.82x [0.82, 0.82] | 0.97x [0.97, 0.97] | 0.84x [0.84, 0.84] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | small | 14 | 24 | 3 | 0.06x [0.00, 0.62] | 0.28x [0.07, 0.62] | 0.26x [0.02, 0.95] |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | large | 12 | 21 | 2 | 0.62x [0.43, 0.89] | 0.74x [0.54, 1.02] | 0.88x [0.78, 0.99] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | small | 22 | 29 | 3 | 0.09x [0.00, 0.67] | 0.21x [0.03, 0.64] | 0.55x [0.20, 0.94] |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | large | 17 | 25 | 3 | 0.78x [0.41, 1.20] | 0.73x [0.53, 0.99] | 0.99x [0.83, 1.16] |
| claude-haiku-5-5@thinking-on (desc_lib) | small | 67 | 13 | 3 | 0.60x [0.26, 0.97] | 0.92x [0.83, 0.99] | 0.57x [0.17, 1.06] |
| claude-haiku-5-5@thinking-on (desc_lib) | large | 62 | 13 | 3 | 0.99x [0.93, 1.04] | 0.95x [0.89, 0.99] | 1.03x [1.02, 1.07] |
| claude-opus-5-5@thinking-on (desc_lib) | small | 72 | 8 | 2 | 1.38x [1.12, 1.85] | 0.97x [0.85, 1.11] | 1.26x [1.01, 1.56] |
| claude-opus-5-5@thinking-on (desc_lib) | large | 72 | 8 | 2 | 1.37x [0.97, 1.92] | 1.06x [0.99, 1.14] | 1.30x [0.96, 1.76] |
| claude-opus-5@thinking-off (desc_lib) | small | 45 | 32 | 4 | 1.85x [1.69, 2.11] | 2.18x [1.95, 2.48] | 0.85x [0.78, 0.93] |
| claude-opus-5@thinking-off (desc_lib) | large | 45 | 32 | 4 | 1.45x [0.64, 3.29] | 1.50x [0.61, 3.67] | 0.97x [0.90, 1.04] |
| claude-opus-5@thinking-on (desc_lib) | small | 77 | 3 | 3 | 2.80x [2.42, 3.35] | 3.42x [2.50, 4.72] | 0.83x [0.77, 0.92] |
| claude-opus-5@thinking-on (desc_lib) | large | 77 | 3 | 3 | 1.72x [0.63, 4.84] | 3.01x [1.73, 6.55] | 0.92x [0.87, 0.95] |
| claude-sonnet-5-5@thinking-on (desc_lib) | small | 79 | 1 | 1 | 0.66x [0.35, 1.01] | 1.18x [1.18, 1.18] | 0.93x [0.93, 0.93] |
| claude-sonnet-5-5@thinking-on (desc_lib) | large | 74 | 1 | 1 | 1.05x [0.97, 1.15] | 1.16x [1.16, 1.16] | 0.93x [0.93, 0.93] |
| claude-sonnet-5@thinking-off (desc_lib) | small | 32 | 35 | 4 | 0.37x [0.11, 0.80] | 0.50x [0.31, 0.80] | 0.74x [0.36, 1.12] |
| claude-sonnet-5@thinking-off (desc_lib) | large | 28 | 32 | 4 | 1.05x [0.94, 1.15] | 1.10x [0.96, 1.23] | 0.95x [0.87, 1.05] |
| claude-sonnet-5@thinking-on (desc_lib) | small | 71 | 9 | 4 | 0.51x [0.22, 0.80] | 0.69x [0.59, 0.80] | 0.74x [0.35, 1.15] |
| claude-sonnet-5@thinking-on (desc_lib) | large | 65 | 9 | 4 | 0.97x [0.84, 1.11] | 0.96x [0.85, 1.13] | 1.01x [0.98, 1.05] |

## Combined measure: passes and is within 2x of gcc at both sizes (share of all answered cells)

