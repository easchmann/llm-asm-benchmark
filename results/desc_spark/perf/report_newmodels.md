## Setup

| host | core | NUMA node | CPU | microcode | kernel | gcc | clang | THP | boost | governor |
|---|---|---|---|---|---|---|---|---|---|---|
| supercomp01a.r-ccs27.riken.jp | 20 | 1 | AMD EPYC 7302 16-Core Processor | 0x830107c | 6.12.0-264.16.1.el10_3.x86_64 | gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5) | clang version 21.1.8 (RESF 21.1.8-1.el10) | [always] madvise never | 1 | performance |

|  |  |
|---|---|
| sessions | 2 |
| timing processes | 5695 |
| answer measurements (final) | 3982 |
| measurements repeated because a neighbour core was busy | 98 |
| accepted although contended after 5 tries | 94 |
| metric | med over the samples of one process |
| gcc-O2-v3 repeated during the run: median / max deviation from its median | 0.12% / 395.12% (376 measurements) |
| re-measured from earlier sessions | 50 |

## Baselines: time of gcc-O2-v3 and speedup of the others over it

**small**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.28x |
| 3mm | 0.705 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.28x |
| atax | 20.8 us | scalar | 0.99x | 1.40x | 1.40x | 0.92x | 0.99x |
| axpy | 3.24 us | scalar | 1.02x | 2.06x | 2.06x | 2.06x | 1.00x |
| bicg | 52 us | scalar | 1.18x | 1.00x | 1.00x | 1.01x | 1.00x |
| dot | 7.44 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| gemm | 0.48 ms | scalar | 0.82x | 4.70x | 4.70x | 4.43x | 0.99x |
| gemver | 37.8 us | scalar | 0.99x | 1.42x | 1.40x | 0.93x | 0.38x |
| gesummv | 29.9 us | scalar | 0.95x | 1.00x | 1.00x | 1.00x | 0.96x |
| heat3d | 0.343 ms | scalar | 0.83x | 2.13x | 2.16x | 2.22x | 0.85x |
| histogram | 7.23 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| jacobi1d | 0.502 ms | scalar | 1.00x | 4.03x | 6.68x | 4.04x | 1.00x |
| jacobi2d | 0.267 ms | scalar | 1.00x | 2.64x | 2.64x | 2.44x | 0.99x |
| lower_bound | 0.367 ms | scalar | 1.00x | 1.00x | 1.00x | 1.04x | 0.98x |
| mvt | 23.6 us | scalar | 1.00x | 1.00x | 1.00x | 0.62x | 1.00x |
| ni_faceflux | 0.909 ms | vectorised | 0.78x | 1.91x | 2.58x | 2.34x | 0.91x |
| ni_flattening | 15.8 us | vectorised | 1.00x | 0.87x | 2.20x | 1.91x | 1.01x |
| nrm2 | 14.9 us | scalar | 1.00x | 1.00x | 3.99x | 0.60x | 1.00x |
| popcount | 5.39 us | scalar | 0.02x | 1.11x | 1.11x | 3.23x | 0.02x |
| prefix_sum | 3.39 us | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.81x |
| scal | 5.62 us | scalar | 0.99x | 3.76x | 3.76x | 3.73x | 1.01x |
| sort8 | 0.103 ms | scalar | 1.00x | 1.00x | 1.00x | 5.55x | 1.02x |
| spark_cfldt | 17.7 us | vectorised | 0.88x | 1.00x | 1.02x | 1.00x | 0.97x |
| spark_faceflux | 0.798 ms | vectorised | 0.75x | 1.89x | 2.21x | 2.23x | 0.90x |
| spark_flattening | 51.1 us | vectorised | 0.88x | 1.06x | 2.63x | 2.32x | 1.04x |
| spark_riemann | 0.103 ms | scalar | 0.95x | 1.08x | 1.19x | 1.27x | 0.97x |
| spark_rkupdate | 47.1 us | scalar | 0.93x | 1.51x | 1.53x | 1.80x | 1.06x |
| spark_shockdetect | 53.1 us | vectorised | 1.00x | 1.00x | 2.96x | 1.05x | 1.00x |
| spark_weno | 0.587 ms | vectorised | 0.79x | 2.25x | 2.72x | 0.82x | 0.84x |
| spmv | 6.89 us | scalar | 1.10x | 1.17x | 0.96x | 1.06x | 0.98x |
| syrk | 0.189 ms | scalar | 0.95x | 1.76x | 1.76x | 0.75x | 0.95x |
| trmm | 0.387 ms | scalar | 1.01x | 1.00x | 1.00x | 0.68x | 0.30x |
| trmv | 8.94 us | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.28x |

**large**

| kernel | gcc-O2-v3 | gcc O2 code | gcc-O2-scalar | gcc-O3-native | gcc-O3-native-fastmath | clang-O3-native | hand |
|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | scalar | 0.99x | 1.00x | 0.99x | 0.62x | 0.28x |
| 3mm | 1.13e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.63x | 0.29x |
| atax | 23.9 ms | scalar | 1.00x | 1.26x | 1.26x | 0.79x | 1.00x |
| axpy | 12.9 ms | scalar | 1.01x | 1.12x | 1.12x | 1.11x | 1.00x |
| bicg | 64.9 ms | scalar | 1.18x | 1.00x | 1.00x | 1.00x | 1.00x |
| dot | 16.7 ms | scalar | 1.00x | 0.99x | 1.49x | 0.60x | 1.00x |
| gemm | 491 ms | scalar | 0.78x | 3.20x | 3.20x | 3.45x | 1.00x |
| gemver | 61.6 ms | scalar | 0.99x | 1.14x | 1.13x | 0.89x | 0.48x |
| gesummv | 36.6 ms | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| heat3d | 104 ms | scalar | 0.82x | 1.99x | 2.02x | 1.98x | 0.82x |
| histogram | 27.2 ms | scalar | 1.00x | 1.01x | 1.01x | 1.00x | 0.98x |
| jacobi1d | 109 ms | scalar | 1.00x | 2.40x | 2.41x | 2.39x | 1.00x |
| jacobi2d | 64.8 ms | scalar | 1.00x | 1.48x | 1.48x | 1.47x | 0.99x |
| lower_bound | 109 ms | scalar | 1.00x | 0.99x | 0.99x | 0.88x | 1.07x |
| mvt | 43.9 ms | scalar | 1.00x | 1.00x | 1.00x | 0.72x | 1.00x |
| ni_faceflux | 234 ms | vectorised | 0.76x | 1.81x | 2.46x | 2.24x | 0.90x |
| ni_flattening | 9.95 ms | vectorised | 0.92x | 0.99x | 1.78x | 1.29x | 0.95x |
| nrm2 | 32 ms | scalar | 1.00x | 0.99x | 2.22x | 0.60x | 1.00x |
| popcount | 13.6 ms | scalar | 0.03x | 1.03x | 1.03x | 1.18x | 0.03x |
| prefix_sum | 12.5 ms | scalar | 1.00x | 1.00x | 1.00x | 1.00x | 0.99x |
| scal | 22 ms | scalar | 0.98x | 1.46x | 1.46x | 1.47x | 1.00x |
| sort8 | 224 ms | scalar | 1.00x | 1.00x | 1.00x | 1.94x | 1.04x |
| spark_cfldt | 5.13 ms | vectorised | 0.91x | 1.00x | 1.04x | 1.02x | 1.01x |
| spark_faceflux | 212 ms | vectorised | 0.75x | 1.81x | 2.17x | 2.17x | 0.92x |
| spark_flattening | 17.9 ms | vectorised | 0.91x | 1.04x | 2.14x | 1.67x | 1.00x |
| spark_riemann | 29.7 ms | scalar | 0.96x | 1.06x | 1.15x | 1.28x | 0.98x |
| spark_rkupdate | 12.8 ms | scalar | 0.93x | 1.38x | 1.39x | 1.47x | 1.06x |
| spark_shockdetect | 14.1 ms | vectorised | 1.00x | 1.01x | 2.71x | 0.99x | 0.99x |
| spark_weno | 153 ms | vectorised | 0.75x | 2.24x | 2.68x | 0.77x | 0.84x |
| spmv | 49.6 ms | scalar | 1.00x | 1.00x | 0.88x | 1.08x | 1.00x |
| syrk | 506 ms | scalar | 0.99x | 1.09x | 1.09x | 0.94x | 1.00x |
| trmm | 1.13e+03 ms | scalar | 1.00x | 1.00x | 1.00x | 0.79x | 0.36x |
| trmv | 8.73 ms | scalar | 1.00x | 1.00x | 1.00x | 0.64x | 0.31x |

## Passing cells that are wrong, crash or time out at the benchmark sizes

| model (run) | passing cells | not ok at benchmark sizes | share | wrong | crash | timeout |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | 30 | 1 | 3% | 0 | 1 | 0 |
| GLM-5.3-Flash (desc_spark) | 146 | 9 | 6% | 0 | 9 | 0 |
| Kimi-K3 (desc_spark) | 117 | 3 | 3% | 0 | 3 | 0 |
| Kimi-K3.1-Pro (desc_spark) | 173 | 18 | 10% | 0 | 18 | 0 |
| MiMo-V2.6-Pro-RL (desc_spark) | 177 | 3 | 2% | 0 | 3 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | 69 | 1 | 1% | 0 | 1 | 0 |
| Qwen3.8-27B@reasoning-none (desc_spark) | 3 | 0 | 0% | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | 21 | 0 | 0% | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | 73 | 3 | 4% | 0 | 3 | 0 |
| claude-haiku-5-5@thinking-on (desc_spark) | 178 | 10 | 6% | 0 | 10 | 0 |
| claude-opus-5-5@thinking-on (desc_spark) | 175 | 0 | 0% | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_spark) | 160 | 1 | 1% | 0 | 1 | 0 |
| claude-opus-5@thinking-on (desc_spark) | 180 | 0 | 0% | 0 | 0 | 0 |
| claude-sonnet-5-5@thinking-on (desc_spark) | 180 | 0 | 0% | 0 | 0 | 0 |
| claude-sonnet-5@thinking-off (desc_spark) | 133 | 14 | 11% | 0 | 14 | 0 |
| claude-sonnet-5@thinking-on (desc_spark) | 178 | 33 | 19% | 0 | 33 | 0 |

<details><summary>cells</summary>

| model (run) | kernel | level | repeat | round | small | large |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | spark_shockdetect | L1 | 0 | 3 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L1 | 0 | 1 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L1 | 1 | 3 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L1 | 2 | 2 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L1 | 3 | 1 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L1 | 4 | 2 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L2 | 1 | 1 | ok | crash |
| GLM-5.3-Flash (desc_spark) | ni_faceflux | L2 | 3 | 2 | ok | crash |
| GLM-5.3-Flash (desc_spark) | spark_faceflux | L1 | 2 | 2 | ok | crash |
| GLM-5.3-Flash (desc_spark) | spark_shockdetect | L1 | 2 | 0 | ok | crash |
| Kimi-K3 (desc_spark) | spark_flattening | L2 | 3 | 0 | ok | crash |
| Kimi-K3 (desc_spark) | spark_shockdetect | L1 | 0 | 0 | ok | crash |
| Kimi-K3 (desc_spark) | spark_shockdetect | L1 | 3 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L1 | 0 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L1 | 1 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L1 | 3 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L1 | 4 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L3 | 0 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L3 | 1 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L3 | 2 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L3 | 3 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | ni_faceflux | L3 | 4 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L1 | 0 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L1 | 1 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L1 | 3 | 0 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L1 | 4 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L2 | 0 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L3 | 0 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L3 | 1 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L3 | 2 | 1 | ok | crash |
| Kimi-K3.1-Pro (desc_spark) | spark_faceflux | L3 | 3 | 0 | ok | crash |
| MiMo-V2.6-Pro-RL (desc_spark) | ni_faceflux | L1 | 1 | 1 | ok | crash |
| MiMo-V2.6-Pro-RL (desc_spark) | spark_faceflux | L1 | 1 | 1 | ok | crash |
| MiMo-V2.6-Pro-RL (desc_spark) | spark_faceflux | L3 | 4 | 4 | ok | crash |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | spark_shockdetect | L1 | 4 | 0 | ok | crash |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | spark_shockdetect | L1 | 0 | 1 | ok | crash |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | spark_shockdetect | L1 | 1 | 0 | ok | crash |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | spark_shockdetect | L1 | 2 | 1 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | ni_faceflux | L1 | 0 | 2 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | ni_faceflux | L1 | 1 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | ni_faceflux | L1 | 2 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | ni_faceflux | L1 | 3 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | ni_faceflux | L2 | 0 | 2 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | spark_faceflux | L3 | 0 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | spark_shockdetect | L1 | 1 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | spark_shockdetect | L1 | 2 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | spark_shockdetect | L2 | 2 | 0 | ok | crash |
| claude-haiku-5-5@thinking-on (desc_spark) | spark_shockdetect | L2 | 3 | 0 | ok | crash |
| claude-opus-5@thinking-off (desc_spark) | spark_faceflux | L2 | 4 | 1 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | ni_faceflux | L1 | 0 | 3 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | ni_faceflux | L1 | 2 | 2 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | ni_faceflux | L1 | 3 | 4 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_faceflux | L1 | 0 | 4 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_faceflux | L2 | 0 | 1 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_faceflux | L2 | 3 | 4 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_faceflux | L3 | 3 | 4 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_faceflux | L3 | 4 | 1 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_flattening | L2 | 0 | 2 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_shockdetect | L1 | 0 | 1 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_shockdetect | L1 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_shockdetect | L1 | 2 | 0 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_shockdetect | L1 | 3 | 1 | ok | crash |
| claude-sonnet-5@thinking-off (desc_spark) | spark_shockdetect | L1 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L1 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L1 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L1 | 2 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L1 | 3 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L1 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L2 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L3 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L3 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L3 | 2 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L3 | 3 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | ni_faceflux | L3 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L1 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L1 | 1 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L1 | 2 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L1 | 3 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L1 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L2 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L2 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L2 | 2 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L2 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L3 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L3 | 1 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L3 | 2 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L3 | 3 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_faceflux | L3 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_flattening | L1 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_flattening | L1 | 4 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_flattening | L2 | 0 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_flattening | L2 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_flattening | L2 | 3 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_shockdetect | L1 | 0 | 1 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_shockdetect | L1 | 1 | 0 | ok | crash |
| claude-sonnet-5@thinking-on (desc_spark) | spark_shockdetect | L1 | 4 | 0 | ok | crash |

</details>

## Speedup over gcc-O2-v3 per model

| model (run) | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | small | 30 | 0.96x [0.77, 1.32] | 30% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | large | 30 | 1.06x [0.94, 1.20] | 63% | 93% | 0% |
| GLM-5.3-Flash (desc_spark) | small | 146 | 0.94x [0.80, 1.11] | 45% | 96% | 0% |
| GLM-5.3-Flash (desc_spark) | large | 146 | 0.98x [0.82, 1.15] | 61% | 90% | 0% |
| Kimi-K3 (desc_spark) | small | 117 | 1.15x [0.96, 1.39] | 55% | 99% | 0% |
| Kimi-K3 (desc_spark) | large | 117 | 1.27x [1.12, 1.41] | 79% | 97% | 0% |
| Kimi-K3.1-Pro (desc_spark) | small | 173 | 1.00x [0.75, 1.38] | 40% | 92% | 0% |
| Kimi-K3.1-Pro (desc_spark) | large | 173 | 0.97x [0.71, 1.32] | 52% | 83% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | small | 177 | 1.13x [0.83, 1.51] | 53% | 93% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | large | 177 | 1.17x [0.85, 1.54] | 63% | 90% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | small | 69 | 1.02x [0.78, 1.35] | 65% | 97% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | large | 69 | 1.13x [0.85, 1.40] | 84% | 97% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | small | 3 | 0.68x [0.68, 0.68] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | large | 3 | 0.73x [0.73, 0.73] | 0% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | small | 21 | 0.82x [0.65, 1.22] | 14% | 90% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | large | 21 | 0.95x [0.78, 1.19] | 38% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | 73 | 0.78x [0.59, 1.10] | 14% | 89% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | 73 | 0.85x [0.64, 1.12] | 41% | 88% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | small | 178 | 0.87x [0.68, 1.13] | 33% | 90% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | large | 178 | 0.90x [0.68, 1.19] | 47% | 87% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | small | 175 | 1.03x [0.87, 1.23] | 46% | 98% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | large | 175 | 1.09x [0.89, 1.34] | 59% | 98% | 0% |
| claude-opus-5@thinking-off (desc_spark) | small | 160 | 1.32x [0.98, 1.86] | 69% | 99% | 0% |
| claude-opus-5@thinking-off (desc_spark) | large | 160 | 1.31x [0.99, 1.77] | 72% | 98% | 0% |
| claude-opus-5@thinking-on (desc_spark) | small | 180 | 1.85x [1.28, 2.66] | 74% | 99% | 0% |
| claude-opus-5@thinking-on (desc_spark) | large | 180 | 1.66x [1.21, 2.26] | 74% | 99% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | small | 180 | 0.96x [0.85, 1.09] | 47% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | large | 180 | 1.02x [0.87, 1.19] | 58% | 97% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | small | 133 | 0.79x [0.63, 1.01] | 40% | 89% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | large | 133 | 0.80x [0.61, 1.05] | 41% | 80% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | small | 178 | 0.84x [0.68, 1.03] | 35% | 90% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | large | 178 | 0.87x [0.69, 1.08] | 40% | 75% | 0% |

## Speedup per model and level

| model (run) | level | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | L0 | small | 5 | 0.70x [0.54, 0.87] | 0% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L0 | large | 5 | 0.79x [0.45, 1.26] | 40% | 80% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L1 | small | 8 | 0.96x [0.74, 1.39] | 25% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L1 | large | 8 | 1.00x [0.90, 1.13] | 38% | 88% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L2 | small | 10 | 0.84x [0.71, 1.00] | 40% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L2 | large | 10 | 1.03x [0.97, 1.13] | 90% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L3 | small | 7 | 1.29x [0.79, 2.97] | 43% | 100% | 0% |
| DeepSeek-V4-Flash (desc_spark) | L3 | large | 7 | 1.30x [0.92, 2.16] | 71% | 100% | 0% |
| GLM-5.3-Flash (desc_spark) | L0 | small | 38 | 0.94x [0.78, 1.20] | 39% | 97% | 0% |
| GLM-5.3-Flash (desc_spark) | L0 | large | 38 | 1.03x [0.84, 1.27] | 66% | 97% | 0% |
| GLM-5.3-Flash (desc_spark) | L1 | small | 40 | 0.94x [0.80, 1.13] | 45% | 100% | 0% |
| GLM-5.3-Flash (desc_spark) | L1 | large | 40 | 1.07x [0.92, 1.23] | 65% | 82% | 0% |
| GLM-5.3-Flash (desc_spark) | L2 | small | 37 | 0.87x [0.68, 1.14] | 51% | 89% | 0% |
| GLM-5.3-Flash (desc_spark) | L2 | large | 37 | 0.91x [0.67, 1.21] | 57% | 84% | 0% |
| GLM-5.3-Flash (desc_spark) | L3 | small | 31 | 1.14x [0.75, 2.20] | 45% | 97% | 0% |
| GLM-5.3-Flash (desc_spark) | L3 | large | 31 | 1.09x [0.80, 1.62] | 55% | 97% | 0% |
| Kimi-K3 (desc_spark) | L0 | small | 29 | 1.14x [0.90, 1.55] | 45% | 100% | 0% |
| Kimi-K3 (desc_spark) | L0 | large | 29 | 1.25x [1.04, 1.61] | 90% | 100% | 0% |
| Kimi-K3 (desc_spark) | L1 | small | 27 | 1.03x [0.74, 1.43] | 56% | 96% | 0% |
| Kimi-K3 (desc_spark) | L1 | large | 27 | 1.16x [0.86, 1.49] | 74% | 93% | 0% |
| Kimi-K3 (desc_spark) | L2 | small | 27 | 1.08x [0.86, 1.42] | 52% | 100% | 0% |
| Kimi-K3 (desc_spark) | L2 | large | 27 | 1.19x [0.94, 1.48] | 78% | 96% | 0% |
| Kimi-K3 (desc_spark) | L3 | small | 34 | 1.19x [1.00, 1.48] | 65% | 100% | 0% |
| Kimi-K3 (desc_spark) | L3 | large | 34 | 1.29x [1.11, 1.49] | 74% | 100% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L0 | small | 45 | 0.84x [0.68, 1.02] | 31% | 91% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L0 | large | 45 | 0.88x [0.70, 1.08] | 47% | 91% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L1 | small | 45 | 0.98x [0.75, 1.36] | 31% | 93% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L1 | large | 45 | 1.01x [0.73, 1.37] | 56% | 78% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L2 | small | 38 | 0.99x [0.64, 1.54] | 45% | 87% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L2 | large | 38 | 1.06x [0.71, 1.59] | 63% | 87% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L3 | small | 45 | 1.19x [0.78, 2.06] | 56% | 98% | 0% |
| Kimi-K3.1-Pro (desc_spark) | L3 | large | 45 | 1.11x [0.74, 1.72] | 44% | 78% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L0 | small | 44 | 1.07x [0.85, 1.35] | 50% | 98% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L0 | large | 44 | 1.13x [0.90, 1.38] | 64% | 98% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L1 | small | 44 | 1.19x [0.86, 1.62] | 59% | 95% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L1 | large | 44 | 1.23x [0.88, 1.66] | 64% | 91% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L2 | small | 45 | 1.05x [0.70, 1.55] | 47% | 82% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L2 | large | 45 | 1.09x [0.73, 1.57] | 60% | 82% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L3 | small | 44 | 1.21x [0.89, 1.62] | 57% | 95% | 0% |
| MiMo-V2.6-Pro-RL (desc_spark) | L3 | large | 44 | 1.24x [0.91, 1.65] | 66% | 91% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L0 | small | 16 | 0.92x [0.79, 1.08] | 69% | 94% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L0 | large | 16 | 1.00x [0.92, 1.09] | 75% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L1 | small | 15 | 1.17x [0.81, 1.86] | 60% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L1 | large | 15 | 1.41x [1.11, 2.01] | 93% | 93% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L2 | small | 21 | 1.20x [0.85, 1.88] | 71% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L2 | large | 21 | 1.35x [1.06, 1.82] | 90% | 100% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L3 | small | 17 | 0.98x [0.73, 1.26] | 59% | 94% | 0% |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | L3 | large | 17 | 1.09x [0.78, 1.41] | 76% | 94% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | L0 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_spark) | L0 | large | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_spark) | L1 | small | 2 | 0.65x [0.65, 0.65] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | L1 | large | 2 | 0.70x [0.70, 0.70] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | L2 | small | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_spark) | L2 | large | 0 | - | - | - | - |
| Qwen3.8-27B@reasoning-none (desc_spark) | L3 | small | 1 | 0.72x [0.72, 0.72] | 0% | 100% | 0% |
| Qwen3.8-27B@reasoning-none (desc_spark) | L3 | large | 1 | 0.80x [0.80, 0.80] | 0% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L0 | small | 1 | 0.98x [0.98, 0.98] | 0% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L0 | large | 1 | 0.88x [0.88, 0.88] | 0% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L1 | small | 3 | 0.70x [0.67, 0.72] | 0% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L1 | large | 3 | 0.95x [0.80, 1.14] | 33% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L2 | small | 10 | 0.68x [0.58, 0.85] | 20% | 80% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L2 | large | 10 | 0.88x [0.75, 1.03] | 40% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L3 | small | 7 | 1.09x [0.72, 2.44] | 14% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | L3 | large | 7 | 1.10x [0.79, 1.84] | 43% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L0 | small | 16 | 0.66x [0.57, 0.75] | 6% | 88% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L0 | large | 16 | 0.77x [0.60, 0.96] | 38% | 94% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L1 | small | 20 | 0.78x [0.59, 1.04] | 15% | 90% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L1 | large | 20 | 0.79x [0.59, 1.01] | 45% | 75% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L2 | small | 21 | 0.66x [0.51, 0.80] | 10% | 81% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L2 | large | 21 | 0.78x [0.56, 1.01] | 33% | 90% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L3 | small | 16 | 1.02x [0.61, 2.29] | 25% | 100% | 0% |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | L3 | large | 16 | 1.00x [0.64, 1.71] | 50% | 94% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L0 | small | 45 | 0.89x [0.73, 1.09] | 29% | 96% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L0 | large | 45 | 0.95x [0.75, 1.19] | 47% | 96% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L1 | small | 45 | 0.86x [0.66, 1.16] | 38% | 93% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L1 | large | 45 | 0.83x [0.56, 1.18] | 44% | 82% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L2 | small | 43 | 0.79x [0.56, 1.11] | 23% | 81% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L2 | large | 43 | 0.83x [0.58, 1.17] | 42% | 79% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L3 | small | 45 | 0.95x [0.70, 1.31] | 42% | 91% | 0% |
| claude-haiku-5-5@thinking-on (desc_spark) | L3 | large | 45 | 0.97x [0.71, 1.27] | 56% | 89% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L0 | small | 45 | 0.98x [0.84, 1.14] | 40% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L0 | large | 45 | 1.04x [0.87, 1.25] | 60% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L1 | small | 44 | 1.08x [0.86, 1.47] | 48% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L1 | large | 44 | 1.13x [0.88, 1.46] | 55% | 100% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L2 | small | 43 | 0.97x [0.76, 1.27] | 35% | 95% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L2 | large | 43 | 1.05x [0.79, 1.39] | 56% | 95% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L3 | small | 43 | 1.12x [0.97, 1.33] | 63% | 98% | 0% |
| claude-opus-5-5@thinking-on (desc_spark) | L3 | large | 43 | 1.17x [0.97, 1.46] | 67% | 98% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L0 | small | 41 | 1.30x [1.01, 1.73] | 66% | 100% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L0 | large | 41 | 1.29x [1.01, 1.67] | 68% | 100% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L1 | small | 39 | 1.18x [0.86, 1.68] | 62% | 100% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L1 | large | 39 | 1.23x [0.89, 1.72] | 67% | 100% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L2 | small | 39 | 1.32x [0.89, 1.94] | 72% | 95% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L2 | large | 39 | 1.35x [0.92, 1.95] | 77% | 92% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L3 | small | 41 | 1.48x [1.07, 2.17] | 78% | 100% | 0% |
| claude-opus-5@thinking-off (desc_spark) | L3 | large | 41 | 1.38x [1.05, 1.83] | 78% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L0 | small | 45 | 1.99x [1.30, 2.89] | 78% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L0 | large | 45 | 1.70x [1.22, 2.32] | 78% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L1 | small | 45 | 1.72x [1.13, 2.61] | 67% | 98% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L1 | large | 45 | 1.61x [1.15, 2.21] | 73% | 98% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L2 | small | 45 | 1.99x [1.38, 2.84] | 78% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L2 | large | 45 | 1.76x [1.29, 2.38] | 78% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L3 | small | 45 | 1.74x [1.22, 2.50] | 73% | 100% | 0% |
| claude-opus-5@thinking-on (desc_spark) | L3 | large | 45 | 1.58x [1.15, 2.19] | 67% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L0 | small | 45 | 0.91x [0.82, 1.01] | 36% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L0 | large | 45 | 0.97x [0.87, 1.11] | 56% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L1 | small | 45 | 0.97x [0.81, 1.19] | 47% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L1 | large | 45 | 1.03x [0.85, 1.24] | 60% | 96% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L2 | small | 45 | 0.95x [0.77, 1.14] | 38% | 89% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L2 | large | 45 | 1.00x [0.79, 1.25] | 51% | 91% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L3 | small | 45 | 1.03x [0.93, 1.16] | 69% | 100% | 0% |
| claude-sonnet-5-5@thinking-on (desc_spark) | L3 | large | 45 | 1.07x [0.94, 1.22] | 67% | 100% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L0 | small | 34 | 0.73x [0.61, 0.88] | 24% | 91% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L0 | large | 34 | 0.80x [0.64, 0.99] | 38% | 91% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L1 | small | 35 | 0.83x [0.65, 1.08] | 43% | 89% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L1 | large | 35 | 0.74x [0.50, 1.05] | 31% | 63% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L2 | small | 29 | 0.85x [0.60, 1.24] | 52% | 83% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L2 | large | 29 | 0.95x [0.68, 1.34] | 45% | 79% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L3 | small | 35 | 0.81x [0.57, 1.14] | 43% | 94% | 0% |
| claude-sonnet-5@thinking-off (desc_spark) | L3 | large | 35 | 0.88x [0.61, 1.20] | 51% | 89% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L0 | small | 45 | 0.80x [0.67, 0.93] | 29% | 91% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L0 | large | 45 | 0.85x [0.68, 1.04] | 40% | 91% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L1 | small | 45 | 0.85x [0.67, 1.11] | 36% | 93% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L1 | large | 45 | 0.98x [0.77, 1.24] | 40% | 64% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L2 | small | 43 | 0.80x [0.61, 1.12] | 35% | 86% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L2 | large | 43 | 0.92x [0.64, 1.41] | 35% | 72% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L3 | small | 45 | 0.91x [0.74, 1.16] | 42% | 91% | 0% |
| claude-sonnet-5@thinking-on (desc_spark) | L3 | large | 45 | 1.03x [0.83, 1.27] | 44% | 73% | 0% |

## Speedup per kernel category (all models)

| category | size | passing cells timed | geomean speedup [95% CI] | as fast as gcc (>= 0.98x) | within 2x | > 10x slower (incl. timeouts) |
|---|---|---|---|---|---|---|
| hydro | small | 1993 | 1.01x [0.82, 1.26] | 47% | 95% | 0% |
| hydro | large | 1993 | 1.05x [0.85, 1.30] | 59% | 91% | 0% |

## LLM asm vs other code: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster. Kernels where both sides have timed code.

| asm model (run) | size | vs same model's C (gcc O2 v3) | vs hand.S | vs gcc O3 native | vs gcc O3 native fast-math | vs clang O3 native |
|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | small | - | 0.94x [0.76, 1.33] | 0.90x [0.69, 1.26] | 0.50x [0.35, 0.70] | 0.63x [0.39, 1.14] |
| DeepSeek-V4-Flash (desc_spark) | large | - | 1.06x [0.92, 1.22] | 0.99x [0.82, 1.20] | 0.62x [0.49, 0.77] | 0.84x [0.66, 1.09] |
| GLM-5.3-Flash (desc_spark) | small | - | 0.97x [0.85, 1.13] | 0.71x [0.51, 0.95] | 0.47x [0.36, 0.63] | 0.61x [0.43, 0.88] |
| GLM-5.3-Flash (desc_spark) | large | - | 1.02x [0.88, 1.18] | 0.75x [0.52, 1.04] | 0.53x [0.39, 0.72] | 0.72x [0.49, 0.98] |
| Kimi-K3 (desc_spark) | small | - | 1.17x [0.97, 1.45] | 0.96x [0.81, 1.18] | 0.61x [0.46, 0.81] | 0.84x [0.58, 1.25] |
| Kimi-K3 (desc_spark) | large | - | 1.30x [1.12, 1.48] | 1.06x [0.86, 1.29] | 0.73x [0.61, 0.88] | 1.07x [0.87, 1.37] |
| Kimi-K3.1-Pro (desc_spark) | small | - | 1.04x [0.81, 1.40] | 0.76x [0.47, 1.20] | 0.50x [0.35, 0.70] | 0.66x [0.43, 1.01] |
| Kimi-K3.1-Pro (desc_spark) | large | - | 1.01x [0.76, 1.35] | 0.74x [0.45, 1.17] | 0.53x [0.35, 0.76] | 0.72x [0.44, 1.09] |
| MiMo-V2.6-Pro-RL (desc_spark) | small | - | 1.17x [0.88, 1.55] | 0.85x [0.54, 1.30] | 0.56x [0.39, 0.79] | 0.74x [0.46, 1.18] |
| MiMo-V2.6-Pro-RL (desc_spark) | large | - | 1.22x [0.91, 1.59] | 0.89x [0.56, 1.37] | 0.63x [0.43, 0.89] | 0.86x [0.52, 1.30] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | small | - | 1.04x [0.83, 1.30] | 0.85x [0.52, 1.25] | 0.50x [0.33, 0.72] | 0.74x [0.53, 1.06] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | large | - | 1.16x [0.91, 1.41] | 0.93x [0.55, 1.36] | 0.61x [0.40, 0.83] | 0.97x [0.82, 1.17] |
| Qwen3.8-27B@reasoning-none (desc_spark) | small | - | 0.70x [0.70, 0.70] | 0.68x [0.68, 0.68] | 0.66x [0.66, 0.66] | 0.68x [0.68, 0.68] |
| Qwen3.8-27B@reasoning-none (desc_spark) | large | - | 0.73x [0.73, 0.73] | 0.73x [0.73, 0.73] | 0.71x [0.71, 0.71] | 0.72x [0.72, 0.72] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | small | - | 0.81x [0.64, 1.21] | 0.77x [0.55, 1.21] | 0.43x [0.31, 0.59] | 0.54x [0.33, 1.04] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | large | - | 0.95x [0.76, 1.22] | 0.88x [0.64, 1.19] | 0.55x [0.44, 0.71] | 0.75x [0.53, 1.08] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | - | 0.80x [0.63, 1.10] | 0.66x [0.40, 1.05] | 0.41x [0.28, 0.61] | 0.57x [0.39, 0.90] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | - | 0.88x [0.68, 1.15] | 0.71x [0.42, 1.09] | 0.49x [0.32, 0.69] | 0.72x [0.55, 0.99] |
| claude-haiku-5-5@thinking-on (desc_spark) | small | - | 0.91x [0.72, 1.14] | 0.66x [0.43, 0.99] | 0.44x [0.31, 0.61] | 0.57x [0.37, 0.86] |
| claude-haiku-5-5@thinking-on (desc_spark) | large | - | 0.94x [0.72, 1.21] | 0.69x [0.43, 1.07] | 0.49x [0.33, 0.71] | 0.67x [0.41, 0.98] |
| claude-opus-5-5@thinking-on (desc_spark) | small | - | 1.07x [0.92, 1.24] | 0.78x [0.55, 1.08] | 0.52x [0.39, 0.69] | 0.67x [0.49, 0.92] |
| claude-opus-5-5@thinking-on (desc_spark) | large | - | 1.14x [0.95, 1.37] | 0.83x [0.57, 1.20] | 0.59x [0.43, 0.80] | 0.81x [0.56, 1.08] |
| claude-opus-5@thinking-off (desc_spark) | small | - | 1.37x [1.04, 1.88] | 1.00x [0.63, 1.59] | 0.66x [0.48, 0.91] | 0.87x [0.56, 1.34] |
| claude-opus-5@thinking-off (desc_spark) | large | - | 1.37x [1.05, 1.82] | 1.00x [0.64, 1.57] | 0.71x [0.50, 0.98] | 0.97x [0.62, 1.43] |
| claude-opus-5@thinking-on (desc_spark) | small | - | 1.92x [1.34, 2.76] | 1.40x [0.85, 2.25] | 0.93x [0.62, 1.42] | 1.21x [0.71, 2.06] |
| claude-opus-5@thinking-on (desc_spark) | large | - | 1.73x [1.26, 2.38] | 1.27x [0.84, 1.88] | 0.90x [0.65, 1.18] | 1.23x [0.75, 1.94] |
| claude-sonnet-5-5@thinking-on (desc_spark) | small | - | 1.00x [0.90, 1.11] | 0.73x [0.53, 0.97] | 0.48x [0.37, 0.65] | 0.63x [0.45, 0.88] |
| claude-sonnet-5-5@thinking-on (desc_spark) | large | - | 1.06x [0.92, 1.22] | 0.78x [0.55, 1.08] | 0.55x [0.41, 0.74] | 0.75x [0.52, 1.02] |
| claude-sonnet-5@thinking-off (desc_spark) | small | - | 0.82x [0.68, 1.01] | 0.60x [0.39, 0.90] | 0.40x [0.28, 0.56] | 0.52x [0.36, 0.75] |
| claude-sonnet-5@thinking-off (desc_spark) | large | - | 0.84x [0.66, 1.06] | 0.61x [0.38, 0.94] | 0.44x [0.29, 0.64] | 0.59x [0.38, 0.85] |
| claude-sonnet-5@thinking-on (desc_spark) | small | - | 0.87x [0.74, 1.03] | 0.64x [0.42, 0.92] | 0.42x [0.30, 0.58] | 0.55x [0.39, 0.76] |
| claude-sonnet-5@thinking-on (desc_spark) | large | - | 0.91x [0.75, 1.10] | 0.67x [0.43, 0.97] | 0.47x [0.33, 0.67] | 0.64x [0.45, 0.88] |

## Fortran baselines: speedup over gcc-O2-v3

The original Flash-X routines (Spark; NewImpl where it agrees with Spark) built with FFLAGS_OPT and called through hydro/fortran_shim.c. fortran-spark and fortran-ni keep the Flash-X arrays between calls and copy the read-only pencil into them once (in/out state on every call); the -asis variants are the verification wrappers, which allocate the arrays and copy the pencil on every call. Values < 1: slower than gcc on ref.c.

**small**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 0.909 ms | - | 0.74x | - | 0.54x |
| ni_flattening | 15.8 us | - | 1.13x | - | 0.44x |
| spark_cfldt | 17.7 us | 0.88x | 0.43x | 0.47x | 0.25x |
| spark_faceflux | 0.798 ms | 0.41x | - | 0.31x | - |
| spark_flattening | 51.1 us | 1.30x | - | 0.88x | - |
| spark_riemann | 0.103 ms | 0.43x | 0.48x | 0.11x | 0.24x |
| spark_rkupdate | 47.1 us | 0.20x | 0.25x | 0.08x | 0.09x |
| spark_shockdetect | 53.1 us | 1.30x | 0.48x | 0.91x | 0.38x |
| spark_weno | 0.587 ms | 0.31x | 0.40x | 0.23x | 0.35x |

**large**

| kernel | gcc-O2-v3 | fortran-spark | fortran-ni | fortran-spark-asis | fortran-ni-asis |
|---|---|---|---|---|---|
| ni_faceflux | 234 ms | - | 0.73x | - | 0.64x |
| ni_flattening | 9.95 ms | - | 1.34x | - | 0.45x |
| spark_cfldt | 5.13 ms | 0.69x | 0.43x | 0.17x | 0.17x |
| spark_faceflux | 212 ms | 0.42x | - | 0.37x | - |
| spark_flattening | 17.9 ms | 1.34x | - | 0.53x | - |
| spark_riemann | 29.7 ms | 0.42x | 0.54x | 0.22x | 0.35x |
| spark_rkupdate | 12.8 ms | 0.09x | 0.24x | 0.06x | 0.15x |
| spark_shockdetect | 14.1 ms | 0.77x | 0.43x | 0.36x | 0.29x |
| spark_weno | 153 ms | 0.31x | 0.41x | 0.28x | 0.38x |

## LLM asm vs the Fortran: geomean of per-kernel ratios [95% CI]

Ratios > 1 mean the LLM asm is faster than the Flash-X routine. Kernels with a Fortran baseline.

| asm model (run) | size | vs Spark Fortran | kernels | vs NewImpl Fortran | kernels |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | small | 1.39x [0.70, 3.27] | 4 | 2.08x [1.00, 3.73] | 4 |
| DeepSeek-V4-Flash (desc_spark) | large | 2.02x [0.87, 6.20] | 4 | 2.22x [1.24, 3.45] | 4 |
| GLM-5.3-Flash (desc_spark) | small | 1.80x [1.16, 3.02] | 7 | 1.93x [1.21, 3.03] | 7 |
| GLM-5.3-Flash (desc_spark) | large | 2.22x [1.37, 4.13] | 7 | 1.94x [1.29, 2.91] | 7 |
| Kimi-K3 (desc_spark) | small | 2.11x [1.18, 4.09] | 6 | 2.45x [1.41, 4.02] | 6 |
| Kimi-K3 (desc_spark) | large | 2.75x [1.49, 5.93] | 6 | 2.58x [1.72, 3.84] | 6 |
| Kimi-K3.1-Pro (desc_spark) | small | 1.96x [1.37, 3.06] | 7 | 2.02x [1.20, 3.48] | 7 |
| Kimi-K3.1-Pro (desc_spark) | large | 2.26x [1.49, 3.96] | 7 | 1.90x [1.16, 3.12] | 7 |
| MiMo-V2.6-Pro-RL (desc_spark) | small | 2.27x [1.51, 3.80] | 7 | 2.31x [1.33, 3.94] | 7 |
| MiMo-V2.6-Pro-RL (desc_spark) | large | 2.73x [1.69, 5.08] | 7 | 2.34x [1.45, 3.75] | 7 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | small | 1.76x [1.10, 3.45] | 5 | 2.05x [1.07, 3.58] | 5 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | large | 2.36x [1.34, 5.49] | 5 | 2.24x [1.41, 3.55] | 5 |
| Qwen3.8-27B@reasoning-none (desc_spark) | small | 0.76x [0.76, 0.76] | 1 | 1.57x [1.57, 1.57] | 1 |
| Qwen3.8-27B@reasoning-none (desc_spark) | large | 1.07x [1.07, 1.07] | 1 | 1.72x [1.72, 1.72] | 1 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | small | 1.15x [0.61, 2.42] | 4 | 1.80x [0.92, 3.22] | 4 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | large | 1.83x [0.79, 4.93] | 4 | 2.01x [1.09, 3.15] | 4 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | 1.35x [0.85, 2.19] | 6 | 1.69x [1.03, 2.77] | 6 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | 1.79x [1.03, 3.55] | 6 | 1.76x [1.17, 2.75] | 6 |
| claude-haiku-5-5@thinking-on (desc_spark) | small | 1.72x [1.22, 2.67] | 7 | 1.75x [1.05, 2.87] | 7 |
| claude-haiku-5-5@thinking-on (desc_spark) | large | 2.09x [1.41, 3.73] | 7 | 1.76x [1.11, 2.74] | 7 |
| claude-opus-5-5@thinking-on (desc_spark) | small | 1.98x [1.34, 3.09] | 7 | 2.01x [1.32, 3.05] | 7 |
| claude-opus-5-5@thinking-on (desc_spark) | large | 2.45x [1.68, 4.19] | 7 | 2.07x [1.45, 2.94] | 7 |
| claude-opus-5@thinking-off (desc_spark) | small | 2.60x [1.76, 4.13] | 7 | 2.57x [1.54, 4.45] | 7 |
| claude-opus-5@thinking-off (desc_spark) | large | 3.03x [1.93, 5.54] | 7 | 2.51x [1.57, 4.12] | 7 |
| claude-opus-5@thinking-on (desc_spark) | small | 3.74x [2.50, 5.96] | 7 | 3.71x [2.04, 7.02] | 7 |
| claude-opus-5@thinking-on (desc_spark) | large | 3.88x [2.30, 7.23] | 7 | 3.20x [1.93, 5.38] | 7 |
| claude-sonnet-5-5@thinking-on (desc_spark) | small | 1.79x [1.10, 2.99] | 7 | 2.01x [1.36, 2.97] | 7 |
| claude-sonnet-5-5@thinking-on (desc_spark) | large | 2.26x [1.39, 3.96] | 7 | 2.04x [1.42, 2.86] | 7 |
| claude-sonnet-5@thinking-off (desc_spark) | small | 1.50x [1.08, 2.34] | 7 | 1.59x [1.01, 2.58] | 7 |
| claude-sonnet-5@thinking-off (desc_spark) | large | 1.81x [1.19, 3.33] | 7 | 1.59x [1.02, 2.50] | 7 |
| claude-sonnet-5@thinking-on (desc_spark) | small | 1.60x [1.12, 2.55] | 7 | 1.66x [1.07, 2.61] | 7 |
| claude-sonnet-5@thinking-on (desc_spark) | large | 1.97x [1.28, 3.65] | 7 | 1.67x [1.10, 2.58] | 7 |

## Reasoning on vs off: speed of cells where both pass (on / off) and pass-and-within-2x

| off | on | size | matched cells | both pass and timed | speed on / off [95% CI] | pass & within 2x, off | pass & within 2x, on | on - off [95% CI] |
|---|---|---|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | 180 | 16 | 1.04x [0.95, 1.14] | 11% | 34% | +24 pts [+9, +38] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | 180 | 16 | 0.99x [0.93, 1.06] | 12% | 36% | +24 pts [+8, +39] |
| claude-opus-5@thinking-off (desc_spark) | claude-opus-5@thinking-on (desc_spark) | small | 180 | 160 | 1.38x [1.07, 1.84] | 87% | 99% | +12 pts [+0, +29] |
| claude-opus-5@thinking-off (desc_spark) | claude-opus-5@thinking-on (desc_spark) | large | 180 | 159 | 1.24x [1.05, 1.56] | 87% | 99% | +12 pts [+0, +29] |
| claude-sonnet-5@thinking-off (desc_spark) | claude-sonnet-5@thinking-on (desc_spark) | small | 180 | 132 | 1.05x [0.99, 1.10] | 59% | 73% | +14 pts [+9, +20] |
| claude-sonnet-5@thinking-off (desc_spark) | claude-sonnet-5@thinking-on (desc_spark) | large | 180 | 116 | 1.07x [0.98, 1.23] | 59% | 74% | +15 pts [+10, +21] |

## First-try passes vs passes after repair (speed of the final passing code)

Ratio > 1: first-try code is faster. Kernels where a model has both kinds of passes.

| model (run) | size | first-try passes timed | repaired passes timed | kernels with both | geomean first try | geomean repaired | first / repaired |
|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | small | 4 | 26 | 3 | 0.85x [0.71, 1.01] | 0.98x [0.77, 1.41] | 0.78x [0.54, 0.95] |
| DeepSeek-V4-Flash (desc_spark) | large | 4 | 25 | 3 | 1.03x [0.90, 1.22] | 1.08x [0.95, 1.24] | 0.87x [0.74, 0.98] |
| GLM-5.3-Flash (desc_spark) | small | 41 | 105 | 8 | 0.92x [0.75, 1.11] | 0.97x [0.81, 1.21] | 0.90x [0.74, 1.06] |
| GLM-5.3-Flash (desc_spark) | large | 40 | 97 | 8 | 0.97x [0.78, 1.16] | 1.01x [0.83, 1.21] | 0.91x [0.78, 1.05] |
| Kimi-K3 (desc_spark) | small | 94 | 23 | 7 | 1.12x [0.94, 1.34] | 1.12x [0.88, 1.46] | 1.00x [0.80, 1.25] |
| Kimi-K3 (desc_spark) | large | 91 | 23 | 7 | 1.23x [1.09, 1.38] | 1.27x [1.06, 1.55] | 0.97x [0.79, 1.19] |
| Kimi-K3.1-Pro (desc_spark) | small | 156 | 17 | 3 | 0.99x [0.74, 1.37] | 0.78x [0.56, 1.43] | 0.78x [0.47, 1.13] |
| Kimi-K3.1-Pro (desc_spark) | large | 147 | 8 | 3 | 0.94x [0.67, 1.31] | 0.79x [0.56, 1.41] | 0.66x [0.47, 0.82] |
| MiMo-V2.6-Pro-RL (desc_spark) | small | 101 | 76 | 9 | 1.15x [0.92, 1.47] | 1.20x [0.85, 1.69] | 0.96x [0.81, 1.16] |
| MiMo-V2.6-Pro-RL (desc_spark) | large | 101 | 73 | 9 | 1.21x [0.96, 1.53] | 1.20x [0.84, 1.64] | 1.01x [0.85, 1.21] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | small | 15 | 54 | 4 | 1.20x [0.83, 1.81] | 0.97x [0.78, 1.23] | 1.21x [0.93, 1.72] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | large | 14 | 54 | 4 | 1.30x [0.97, 1.76] | 1.09x [0.84, 1.34] | 1.12x [0.90, 1.56] |
| Qwen3.8-27B@reasoning-none (desc_spark) | small | 1 | 2 | 1 | 0.60x [0.60, 0.60] | 0.72x [0.72, 0.72] | 0.83x [0.83, 0.83] |
| Qwen3.8-27B@reasoning-none (desc_spark) | large | 1 | 2 | 1 | 0.63x [0.63, 0.63] | 0.79x [0.79, 0.79] | 0.79x [0.79, 0.79] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | small | 1 | 20 | 1 | 0.96x [0.96, 0.96] | 0.81x [0.65, 1.21] | 1.43x [1.43, 1.43] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | large | 1 | 20 | 1 | 1.22x [1.22, 1.22] | 0.94x [0.78, 1.19] | 1.21x [1.21, 1.21] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | 17 | 56 | 5 | 0.75x [0.62, 0.96] | 0.82x [0.60, 1.19] | 0.80x [0.62, 0.99] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | 16 | 54 | 5 | 0.84x [0.71, 1.03] | 0.88x [0.64, 1.20] | 0.80x [0.59, 0.98] |
| claude-haiku-5-5@thinking-on (desc_spark) | small | 148 | 30 | 8 | 0.88x [0.69, 1.14] | 0.79x [0.61, 1.01] | 1.03x [0.95, 1.12] |
| claude-haiku-5-5@thinking-on (desc_spark) | large | 140 | 28 | 8 | 0.92x [0.69, 1.20] | 0.85x [0.61, 1.15] | 1.03x [0.94, 1.12] |
| claude-opus-5-5@thinking-on (desc_spark) | small | 157 | 18 | 5 | 1.05x [0.88, 1.26] | 0.76x [0.58, 0.98] | 1.27x [1.02, 1.56] |
| claude-opus-5-5@thinking-on (desc_spark) | large | 157 | 18 | 5 | 1.10x [0.90, 1.37] | 0.89x [0.63, 1.25] | 1.23x [0.99, 1.52] |
| claude-opus-5@thinking-off (desc_spark) | small | 103 | 57 | 9 | 1.37x [0.98, 1.97] | 1.21x [0.92, 1.66] | 1.13x [0.96, 1.35] |
| claude-opus-5@thinking-off (desc_spark) | large | 103 | 56 | 9 | 1.36x [0.99, 1.87] | 1.18x [0.92, 1.52] | 1.15x [0.99, 1.34] |
| claude-opus-5@thinking-on (desc_spark) | small | 168 | 12 | 4 | 1.87x [1.28, 2.70] | 0.93x [0.89, 0.98] | 1.41x [0.91, 2.63] |
| claude-opus-5@thinking-on (desc_spark) | large | 168 | 12 | 4 | 1.68x [1.22, 2.30] | 0.91x [0.86, 0.98] | 1.42x [0.91, 2.67] |
| claude-sonnet-5-5@thinking-on (desc_spark) | small | 166 | 14 | 8 | 0.96x [0.85, 1.09] | 0.97x [0.79, 1.18] | 0.99x [0.83, 1.16] |
| claude-sonnet-5-5@thinking-on (desc_spark) | large | 166 | 14 | 8 | 1.02x [0.87, 1.18] | 1.02x [0.83, 1.26] | 0.99x [0.87, 1.12] |
| claude-sonnet-5@thinking-off (desc_spark) | small | 36 | 97 | 7 | 0.94x [0.70, 1.26] | 0.78x [0.62, 0.97] | 1.08x [0.98, 1.22] |
| claude-sonnet-5@thinking-off (desc_spark) | large | 33 | 86 | 7 | 0.98x [0.72, 1.27] | 0.79x [0.61, 1.01] | 1.07x [0.98, 1.19] |
| claude-sonnet-5@thinking-on (desc_spark) | small | 160 | 18 | 7 | 0.83x [0.68, 1.00] | 0.97x [0.70, 1.38] | 0.82x [0.67, 1.01] |
| claude-sonnet-5@thinking-on (desc_spark) | large | 134 | 11 | 6 | 0.86x [0.69, 1.06] | 1.04x [0.71, 1.44] | 0.90x [0.77, 1.02] |

## Combined measure: passes and is within 2x of gcc at both sizes (share of all answered cells)

| model (run) | cells | pass, first try | pass & within 2x, first try [95% CI] | pass, after repair | pass & within 2x, after repair [95% CI] |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | 180 | 2% | 2.22% [0.00, 5.00] | 17% | 15.56% [6.11, 25.00] |
| GLM-5.3-Flash (desc_spark) | 180 | 23% | 21.67% [12.78, 30.56] | 81% | 72.78% [55.56, 88.33] |
| Kimi-K3 (desc_spark) | 119 | 79% | 75.63% [57.94, 87.39] | 98% | 94.96% [89.06, 98.60] |
| Kimi-K3.1-Pro (desc_spark) | 180 | 87% | 75.56% [47.78, 100.00] | 96% | 80.00% [56.67, 100.00] |
| MiMo-V2.6-Pro-RL (desc_spark) | 180 | 56% | 55.56% [38.33, 69.44] | 98% | 88.89% [76.67, 98.33] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | 180 | 8% | 7.78% [1.67, 14.44] | 38% | 36.67% [15.00, 58.89] |
| Qwen3.8-27B@reasoning-none (desc_spark) | 180 | 1% | 0.56% [0.00, 1.67] | 2% | 1.67% [0.00, 5.00] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | 180 | 1% | 0.56% [0.00, 1.67] | 12% | 10.56% [3.33, 18.33] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | 180 | 9% | 7.22% [1.67, 13.33] | 41% | 33.89% [12.78, 55.00] |
| claude-haiku-5-5@thinking-on (desc_spark) | 180 | 82% | 71.67% [56.11, 83.89] | 99% | 83.89% [66.67, 97.78] |
| claude-opus-5-5@thinking-on (desc_spark) | 180 | 87% | 86.11% [73.89, 95.56] | 97% | 95.56% [89.44, 99.44] |
| claude-opus-5@thinking-off (desc_spark) | 180 | 57% | 57.22% [36.67, 74.44] | 89% | 87.22% [70.00, 100.00] |
| claude-opus-5@thinking-on (desc_spark) | 180 | 93% | 92.78% [84.44, 99.44] | 100% | 99.44% [98.33, 100.00] |
| claude-sonnet-5-5@thinking-on (desc_spark) | 180 | 92% | 88.89% [81.67, 95.00] | 100% | 96.11% [90.56, 100.00] |
| claude-sonnet-5@thinking-off (desc_spark) | 180 | 20% | 16.67% [7.22, 27.22] | 74% | 58.89% [38.33, 77.22] |
| claude-sonnet-5@thinking-on (desc_spark) | 180 | 89% | 67.78% [48.33, 84.44] | 99% | 73.33% [52.78, 91.67] |

## Static SIMD profile of the passing code (disassembly of the timed object)

packed share = packed / (packed + scalar) vector arithmetic instructions (add, mul, FMA, ...), static count; vectorised code keeps a scalar remainder loop, so gcc -O3 lands at 0.4-0.5. Integer kernels without vector arithmetic count as 0.

| model (run) | programs | use ymm | use FMA | mean packed share | vectorised (any packed arithmetic) | small: vectorised | small: scalar only | large: vectorised | large: scalar only |
|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | 30 | 0% | 0% | 0.09 | 77% | 0.99x [0.74, 1.61] | 0.80x [0.54, 0.97] | 1.14x [0.93, 1.41] | 0.76x [0.45, 1.03] |
| GLM-5.3-Flash (desc_spark) | 146 | 12% | 0% | 0.13 | 81% | 0.95x [0.81, 1.13] | 1.35x [0.75, 3.61] | 1.00x [0.83, 1.18] | 1.22x [0.79, 2.10] |
| Kimi-K3 (desc_spark) | 117 | 10% | 0% | 0.15 | 85% | 1.17x [0.97, 1.41] | 1.09x [0.93, 1.27] | 1.29x [1.16, 1.41] | 1.05x [0.94, 1.17] |
| Kimi-K3.1-Pro (desc_spark) | 173 | 3% | 0% | 0.07 | 80% | 1.03x [0.76, 1.46] | 1.02x [0.79, 1.37] | 1.01x [0.72, 1.39] | 0.90x [0.79, 0.98] |
| MiMo-V2.6-Pro-RL (desc_spark) | 177 | 17% | 0% | 0.20 | 86% | 1.18x [0.86, 1.60] | 0.74x [0.48, 1.11] | 1.23x [0.89, 1.62] | 0.69x [0.46, 0.96] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | 69 | 3% | 0% | 0.11 | 86% | 1.07x [0.79, 1.42] | 1.09x [1.00, 1.18] | 1.18x [0.88, 1.47] | 1.05x [1.02, 1.07] |
| Qwen3.8-27B@reasoning-none (desc_spark) | 3 | 0% | 0% | 0.17 | 67% | 0.72x [0.72, 0.72] | 0.60x [0.60, 0.60] | 0.79x [0.79, 0.79] | 0.63x [0.63, 0.63] |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | 21 | 0% | 0% | 0.08 | 67% | 0.91x [0.63, 1.68] | 0.78x [0.66, 0.92] | 1.09x [0.86, 1.47] | 0.84x [0.74, 0.96] |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | 73 | 0% | 0% | 0.05 | 41% | 0.83x [0.54, 1.35] | 0.76x [0.58, 1.06] | 0.94x [0.58, 1.37] | 0.83x [0.63, 1.08] |
| claude-haiku-5-5@thinking-on (desc_spark) | 178 | 0% | 0% | 0.06 | 67% | 0.91x [0.69, 1.22] | 0.85x [0.63, 1.15] | 0.95x [0.70, 1.25] | 0.79x [0.55, 1.09] |
| claude-opus-5-5@thinking-on (desc_spark) | 175 | 2% | 0% | 0.07 | 81% | 1.04x [0.87, 1.24] | 1.10x [1.03, 1.18] | 1.08x [0.88, 1.33] | 1.04x [1.02, 1.06] |
| claude-opus-5@thinking-off (desc_spark) | 160 | 14% | 3% | 0.13 | 91% | 1.32x [0.97, 1.88] | 1.30x [1.14, 1.48] | 1.33x [0.99, 1.80] | 1.07x [0.94, 1.21] |
| claude-opus-5@thinking-on (desc_spark) | 180 | 51% | 0% | 0.34 | 87% | 2.03x [1.42, 2.86] | 1.19x [0.93, 1.52] | 1.79x [1.32, 2.45] | 1.04x [0.94, 1.15] |
| claude-sonnet-5-5@thinking-on (desc_spark) | 180 | 2% | 0% | 0.06 | 83% | 0.97x [0.85, 1.12] | 1.09x [0.99, 1.20] | 1.03x [0.87, 1.20] | 1.12x [0.98, 1.44] |
| claude-sonnet-5@thinking-off (desc_spark) | 133 | 0% | 0% | 0.06 | 72% | 0.78x [0.61, 0.99] | 0.97x [0.61, 1.62] | 0.78x [0.57, 1.04] | 0.89x [0.62, 1.31] |
| claude-sonnet-5@thinking-on (desc_spark) | 178 | 0% | 0% | 0.05 | 76% | 0.79x [0.64, 1.00] | 0.89x [0.64, 1.37] | 0.84x [0.65, 1.07] | 0.84x [0.62, 1.12] |

## Speedup by packed share (all LLM code, kernels with floating-point vector work)

| packed share | programs | geomean speedup small | geomean speedup large |
|---|---|---|---|
| 0 | 573 | 0.82x [0.69, 1.01] | 0.85x [0.70, 1.02] |
| 0-0.5 | 1302 | 1.01x [0.82, 1.28] | 1.07x [0.85, 1.32] |
| 0.5-0.99 | 101 | 2.45x [1.82, 3.40] | 2.03x [1.62, 2.62] |
| 1 | 17 | 2.85x [2.85, 2.85] | 2.81x [2.81, 2.81] |

## Hardware counters: where the speedup over gcc-O2-v3 comes from

speedup = instruction factor x IPC factor x clock factor, with instruction factor = gcc instructions / LLM instructions (> 1: fewer instructions) and IPC factor = LLM instructions per cycle / gcc's. The clock factor should be 1; it checks that the time-based speedup matches the cycle-based one. Misses are LLM / gcc per call ((x + 1) / (gcc + 1)); > 1 means more misses. User-mode counts, median over the samples of one process.

| model (run) | size | programs | speedup [95% CI] | instruction factor [95% CI] | IPC factor [95% CI] | clock factor | L1D misses | L2 misses | branch misses | of the > 2x slower: > 2x the instructions |
|---|---|---|---|---|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_spark) | small | 30 | 0.96x [0.77, 1.32] | 0.91x [0.78, 1.07] | 1.05x [0.87, 1.31] | 1.000 | 1.02x | 0.87x | 1.38x | - of 0 |
| DeepSeek-V4-Flash (desc_spark) | large | 29 | 1.06x [0.94, 1.20] | 0.91x [0.78, 1.07] | 1.17x [0.97, 1.41] | 1.001 | 1.00x | 0.90x | 0.80x | 0% of 1 |
| GLM-5.3-Flash (desc_spark) | small | 146 | 0.94x [0.80, 1.11] | 1.06x [0.85, 1.33] | 0.88x [0.78, 0.99] | 0.999 | 1.13x | 1.11x | 1.33x | 33% of 6 |
| GLM-5.3-Flash (desc_spark) | large | 137 | 0.98x [0.82, 1.15] | 1.06x [0.84, 1.33] | 0.93x [0.81, 1.07] | 1.001 | 1.01x | 0.99x | 0.74x | 33% of 6 |
| Kimi-K3 (desc_spark) | small | 117 | 1.15x [0.96, 1.39] | 1.31x [1.09, 1.52] | 0.88x [0.74, 1.05] | 1.000 | 1.01x | 0.90x | 0.64x | 0% of 1 |
| Kimi-K3 (desc_spark) | large | 114 | 1.27x [1.12, 1.41] | 1.31x [1.09, 1.50] | 0.97x [0.83, 1.11] | 1.001 | 1.00x | 0.99x | 0.12x | - of 0 |
| Kimi-K3.1-Pro (desc_spark) | small | 173 | 1.00x [0.75, 1.38] | 1.05x [0.78, 1.43] | 0.95x [0.83, 1.10] | 0.997 | 1.19x | 1.01x | 2.50x | 15% of 13 |
| Kimi-K3.1-Pro (desc_spark) | large | 155 | 0.97x [0.71, 1.32] | 1.03x [0.75, 1.43] | 0.94x [0.85, 1.04] | 1.000 | 1.01x | 1.04x | 2.01x | 18% of 11 |
| MiMo-V2.6-Pro-RL (desc_spark) | small | 177 | 1.13x [0.83, 1.51] | 1.15x [0.84, 1.56] | 0.98x [0.87, 1.12] | 0.998 | 1.05x | 0.83x | 0.76x | 85% of 13 |
| MiMo-V2.6-Pro-RL (desc_spark) | large | 174 | 1.17x [0.85, 1.54] | 1.15x [0.84, 1.56] | 1.01x [0.88, 1.18] | 1.000 | 1.01x | 0.99x | 0.17x | 79% of 14 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | small | 69 | 1.02x [0.78, 1.35] | 1.12x [0.83, 1.50] | 0.91x [0.77, 1.09] | 0.997 | 1.01x | 0.79x | 1.73x | 0% of 2 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | large | 68 | 1.13x [0.85, 1.40] | 1.12x [0.83, 1.50] | 1.00x [0.84, 1.20] | 1.000 | 1.00x | 1.01x | 0.63x | 0% of 1 |
| Qwen3.8-27B@reasoning-none (desc_spark) | small | 3 | 0.68x [0.68, 0.68] | 0.96x [0.96, 0.96] | 0.70x [0.70, 0.70] | 1.000 | 1.00x | 0.20x | 8.19x | - of 0 |
| Qwen3.8-27B@reasoning-none (desc_spark) | large | 3 | 0.73x [0.73, 0.73] | 0.97x [0.97, 0.97] | 0.76x [0.76, 0.76] | 0.999 | 1.00x | 1.01x | 4.53x | - of 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | small | 21 | 0.82x [0.65, 1.22] | 0.68x [0.53, 0.90] | 1.21x [0.97, 1.49] | 1.000 | 1.00x | 0.78x | 1.50x | 0% of 2 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | large | 21 | 0.95x [0.78, 1.19] | 0.68x [0.53, 0.90] | 1.39x [1.14, 1.72] | 1.001 | 1.00x | 0.94x | 0.56x | - of 0 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | small | 73 | 0.78x [0.59, 1.10] | 0.72x [0.57, 0.88] | 1.09x [0.96, 1.29] | 0.996 | 1.05x | 1.05x | 2.75x | 50% of 8 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | large | 70 | 0.85x [0.64, 1.12] | 0.74x [0.57, 0.96] | 1.15x [1.03, 1.32] | 1.000 | 1.01x | 0.92x | 3.40x | 83% of 6 |
| claude-haiku-5-5@thinking-on (desc_spark) | small | 178 | 0.87x [0.68, 1.13] | 0.90x [0.66, 1.24] | 0.98x [0.84, 1.12] | 0.998 | 1.08x | 0.98x | 2.32x | 76% of 17 |
| claude-haiku-5-5@thinking-on (desc_spark) | large | 168 | 0.90x [0.68, 1.19] | 0.89x [0.64, 1.24] | 1.01x [0.92, 1.14] | 1.001 | 1.01x | 1.00x | 1.58x | 86% of 14 |
| claude-opus-5-5@thinking-on (desc_spark) | small | 175 | 1.03x [0.87, 1.23] | 1.10x [0.86, 1.44] | 0.94x [0.81, 1.08] | 0.999 | 1.01x | 0.94x | 1.38x | 100% of 3 |
| claude-opus-5-5@thinking-on (desc_spark) | large | 175 | 1.09x [0.89, 1.34] | 1.10x [0.86, 1.44] | 0.99x [0.88, 1.11] | 1.001 | 1.00x | 0.98x | 0.62x | 100% of 3 |
| claude-opus-5@thinking-off (desc_spark) | small | 160 | 1.32x [0.98, 1.86] | 1.22x [0.90, 1.66] | 1.09x [0.93, 1.29] | 1.000 | 1.01x | 0.88x | 0.58x | 100% of 2 |
| claude-opus-5@thinking-off (desc_spark) | large | 159 | 1.31x [0.99, 1.77] | 1.21x [0.89, 1.65] | 1.08x [0.93, 1.27] | 1.000 | 1.00x | 0.89x | 0.16x | 100% of 2 |
| claude-opus-5@thinking-on (desc_spark) | small | 180 | 1.85x [1.28, 2.66] | 1.80x [1.26, 2.56] | 1.03x [0.90, 1.21] | 1.002 | 1.00x | 0.90x | 0.35x | 0% of 1 |
| claude-opus-5@thinking-on (desc_spark) | large | 180 | 1.66x [1.21, 2.26] | 1.80x [1.26, 2.57] | 0.92x [0.74, 1.11] | 1.000 | 1.00x | 0.99x | 0.05x | 0% of 1 |
| claude-sonnet-5-5@thinking-on (desc_spark) | small | 180 | 0.96x [0.85, 1.09] | 1.03x [0.82, 1.29] | 0.93x [0.78, 1.09] | 0.999 | 1.00x | 0.88x | 0.86x | 57% of 7 |
| claude-sonnet-5-5@thinking-on (desc_spark) | large | 180 | 1.02x [0.87, 1.19] | 1.03x [0.82, 1.30] | 0.98x [0.87, 1.11] | 1.001 | 1.00x | 0.97x | 0.36x | 50% of 6 |
| claude-sonnet-5@thinking-off (desc_spark) | small | 133 | 0.79x [0.63, 1.01] | 0.72x [0.58, 0.90] | 1.11x [1.02, 1.20] | 0.997 | 1.27x | 1.29x | 2.30x | 50% of 14 |
| claude-sonnet-5@thinking-off (desc_spark) | large | 119 | 0.80x [0.61, 1.05] | 0.70x [0.55, 0.89] | 1.14x [1.03, 1.30] | 1.001 | 1.01x | 0.94x | 1.45x | 50% of 12 |
| claude-sonnet-5@thinking-on (desc_spark) | small | 178 | 0.84x [0.68, 1.03] | 0.87x [0.69, 1.10] | 0.97x [0.88, 1.03] | 0.998 | 1.25x | 1.20x | 1.25x | 24% of 17 |
| claude-sonnet-5@thinking-on (desc_spark) | large | 145 | 0.87x [0.69, 1.08] | 0.85x [0.68, 1.06] | 1.02x [0.92, 1.15] | 1.001 | 1.00x | 0.98x | 0.81x | 36% of 11 |

## Appendix: per kernel and model (geomean speedup, [min, max])

**small**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_spark) | GLM-5.3-Flash (desc_spark) | Kimi-K3 (desc_spark) | Kimi-K3.1-Pro (desc_spark) | MiMo-V2.6-Pro-RL (desc_spark) | NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | Qwen3.8-27B@reasoning-none (desc_spark) | claude-haiku-4-5-20251001@thinking-off (desc_spark) | claude-haiku-4-5-20251001@thinking-on (desc_spark) | claude-haiku-5-5@thinking-on (desc_spark) | claude-opus-5-5@thinking-on (desc_spark) | claude-opus-5@thinking-off (desc_spark) | claude-opus-5@thinking-on (desc_spark) | claude-sonnet-5-5@thinking-on (desc_spark) | claude-sonnet-5@thinking-off (desc_spark) | claude-sonnet-5@thinking-on (desc_spark) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 0.466 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| 3mm | 0.705 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| atax | 20.8 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| axpy | 3.24 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| bicg | 52 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| dot | 7.44 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemm | 0.48 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemver | 37.8 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gesummv | 29.9 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| heat3d | 0.343 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| histogram | 7.23 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi1d | 0.502 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi2d | 0.267 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lower_bound | 0.367 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| mvt | 23.6 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_faceflux | 0.909 ms | - | 0.74 [0.44, 1.02] n=14 | - | 0.61 [0.31, 1.06] n=17 | 0.66 [0.43, 1.06] n=20 | - | - | - | - | 0.54 [0.16, 0.95] n=19 | 0.82 [0.48, 2.32] n=19 | 0.81 [0.47, 1.98] n=9 | 1.11 [0.70, 2.48] n=20 | 0.75 [0.43, 1.18] n=20 | 0.54 [0.27, 0.74] n=9 | 0.59 [0.35, 0.97] n=19 |
| ni_flattening | 15.8 us | 0.74 [0.63, 0.88] n=6 | 0.78 [0.64, 1.32] n=19 | 0.76 [0.37, 1.30] n=20 | 0.95 [0.61, 1.34] n=20 | 0.88 [0.64, 2.03] n=20 | 0.74 [0.33, 1.23] n=14 | - | 0.72 [0.62, 0.96] n=5 | 0.73 [0.61, 1.20] n=14 | 0.78 [0.63, 1.06] n=20 | 0.84 [0.64, 1.34] n=20 | 1.17 [0.63, 2.00] n=20 | 1.41 [0.59, 2.52] n=20 | 1.01 [0.58, 1.36] n=20 | 0.83 [0.61, 1.24] n=17 | 0.82 [0.63, 1.92] n=20 |
| nrm2 | 14.9 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| popcount | 5.39 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| prefix_sum | 3.39 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| scal | 5.62 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| sort8 | 0.103 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_cfldt | 17.7 us | 0.89 [0.72, 1.02] n=6 | 0.96 [0.74, 1.02] n=19 | 1.01 [0.75, 1.77] n=20 | 0.96 [0.75, 1.02] n=20 | 1.25 [0.96, 3.77] n=18 | 0.97 [0.75, 1.02] n=18 | 0.68 [0.60, 0.72] n=3 | 0.69 [0.38, 0.98] n=8 | 0.81 [0.38, 1.02] n=18 | 0.99 [0.97, 1.02] n=20 | 0.99 [0.95, 1.02] n=20 | 1.06 [0.75, 3.72] n=20 | 3.13 [1.02, 4.05] n=20 | 0.99 [0.97, 1.02] n=20 | 0.95 [0.74, 1.02] n=18 | 0.95 [0.73, 1.04] n=20 |
| spark_faceflux | 0.798 ms | - | 0.64 [0.21, 1.09] n=9 | - | 0.58 [0.39, 0.84] n=16 | 0.53 [0.29, 0.84] n=20 | - | - | - | - | 0.50 [0.23, 0.82] n=19 | 0.70 [0.40, 1.80] n=17 | 0.75 [0.58, 0.88] n=12 | 0.86 [0.41, 2.33] n=20 | 0.70 [0.40, 1.05] n=20 | 0.52 [0.44, 0.67] n=6 | 0.59 [0.36, 0.80] n=19 |
| spark_flattening | 51.1 us | 0.74 [0.64, 0.93] n=7 | 1.10 [0.63, 3.92] n=17 | 1.09 [0.61, 2.74] n=20 | 1.59 [0.70, 4.71] n=20 | 1.90 [0.69, 2.85] n=20 | 1.38 [0.79, 3.38] n=10 | - | 0.62 [0.53, 0.73] n=2 | 0.69 [0.44, 0.82] n=12 | 1.42 [0.80, 2.72] n=20 | 1.71 [0.68, 3.91] n=20 | 2.71 [0.69, 3.95] n=20 | 3.76 [2.04, 7.37] n=20 | 0.94 [0.68, 2.06] n=20 | 1.13 [0.58, 3.50] n=15 | 1.23 [0.48, 2.93] n=20 |
| spark_riemann | 0.103 ms | - | 0.86 [0.52, 1.06] n=19 | 0.95 [0.81, 1.17] n=14 | 0.79 [0.60, 1.00] n=20 | 0.88 [0.70, 1.11] n=19 | - | - | - | 0.74 [0.74, 0.74] n=1 | 0.71 [0.47, 0.92] n=20 | 1.03 [0.95, 1.13] n=20 | 0.99 [0.73, 5.28] n=19 | 0.93 [0.65, 1.13] n=20 | 1.01 [0.86, 1.18] n=20 | 0.65 [0.46, 0.83] n=15 | 0.73 [0.48, 0.93] n=20 |
| spark_rkupdate | 47.1 us | 0.96 [0.83, 1.08] n=4 | 1.32 [0.84, 1.78] n=18 | 1.41 [0.84, 2.09] n=15 | 1.37 [0.84, 1.98] n=20 | 1.50 [1.06, 1.90] n=20 | 1.21 [0.83, 1.52] n=10 | - | 0.70 [0.67, 0.72] n=3 | 0.71 [0.56, 0.87] n=14 | 1.15 [0.84, 1.45] n=20 | 1.21 [0.83, 1.58] n=20 | 1.74 [1.38, 2.12] n=20 | 1.73 [1.46, 2.18] n=20 | 1.18 [0.83, 1.42] n=20 | 1.05 [0.79, 1.29] n=17 | 1.14 [0.80, 1.46] n=20 |
| spark_shockdetect | 53.1 us | 1.72 [0.54, 6.50] n=7 | 1.41 [0.42, 10.16] n=16 | 1.62 [0.95, 4.87] n=20 | 2.51 [1.00, 9.53] n=20 | 2.29 [1.00, 9.07] n=20 | 1.55 [1.00, 3.05] n=14 | - | 1.75 [1.00, 5.39] n=3 | 1.91 [0.81, 7.50] n=8 | 1.67 [1.00, 8.26] n=20 | 1.46 [1.00, 3.00] n=19 | 3.26 [1.00, 9.54] n=20 | 3.32 [1.74, 9.50] n=20 | 1.33 [0.89, 2.99] n=20 | 1.44 [1.00, 7.50] n=18 | 1.32 [0.38, 5.58] n=20 |
| spark_weno | 0.587 ms | - | 0.91 [0.35, 2.77] n=15 | 1.46 [0.54, 3.59] n=8 | 0.73 [0.34, 3.68] n=20 | 1.33 [0.42, 3.65] n=20 | 0.62 [0.45, 0.90] n=3 | - | - | 0.43 [0.35, 0.51] n=6 | 0.73 [0.52, 0.90] n=20 | 0.88 [0.71, 2.79] n=20 | 1.07 [0.74, 3.88] n=20 | 3.04 [0.87, 3.88] n=20 | 0.92 [0.74, 1.11] n=20 | 0.50 [0.29, 0.73] n=18 | 0.56 [0.32, 1.08] n=20 |
| spmv | 6.89 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| syrk | 0.189 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmm | 0.387 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmv | 8.94 us | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |

**large**

| kernel | gcc-O2-v3 | DeepSeek-V4-Flash (desc_spark) | GLM-5.3-Flash (desc_spark) | Kimi-K3 (desc_spark) | Kimi-K3.1-Pro (desc_spark) | MiMo-V2.6-Pro-RL (desc_spark) | NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | Qwen3.8-27B@reasoning-none (desc_spark) | claude-haiku-4-5-20251001@thinking-off (desc_spark) | claude-haiku-4-5-20251001@thinking-on (desc_spark) | claude-haiku-5-5@thinking-on (desc_spark) | claude-opus-5-5@thinking-on (desc_spark) | claude-opus-5@thinking-off (desc_spark) | claude-opus-5@thinking-on (desc_spark) | claude-sonnet-5-5@thinking-on (desc_spark) | claude-sonnet-5@thinking-off (desc_spark) | claude-sonnet-5@thinking-on (desc_spark) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | 1.07e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| 3mm | 1.13e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| atax | 23.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| axpy | 12.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| bicg | 64.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| dot | 16.7 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemm | 491 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gemver | 61.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| gesummv | 36.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| heat3d | 104 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| histogram | 27.2 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi1d | 109 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| jacobi2d | 64.8 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| lower_bound | 109 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| mvt | 43.9 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| ni_faceflux | 234 ms | - | 0.66 [0.43, 0.93] n=7 | - | 0.48 [0.31, 0.57] n=8 | 0.64 [0.43, 0.95] n=19 | - | - | - | - | 0.48 [0.16, 0.93] n=14 | 0.80 [0.49, 2.17] n=19 | 0.80 [0.46, 1.90] n=9 | 1.07 [0.70, 2.34] n=20 | 0.74 [0.43, 1.16] n=20 | 0.48 [0.27, 0.72] n=6 | 0.53 [0.36, 0.80] n=8 |
| ni_flattening | 9.95 ms | 1.24 [1.14, 1.34] n=6 | 1.36 [1.21, 1.60] n=19 | 1.43 [0.86, 1.78] n=20 | 1.49 [1.29, 1.67] n=20 | 1.59 [1.29, 2.26] n=20 | 1.39 [0.77, 1.61] n=14 | - | 1.05 [0.84, 1.22] n=5 | 1.19 [0.88, 1.33] n=14 | 1.38 [1.25, 1.50] n=20 | 1.46 [1.30, 1.71] n=20 | 1.77 [1.42, 2.05] n=20 | 1.94 [0.81, 2.49] n=20 | 1.52 [1.21, 1.73] n=20 | 1.29 [1.17, 1.43] n=17 | 1.34 [1.15, 1.64] n=20 |
| nrm2 | 32 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| popcount | 13.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| prefix_sum | 12.5 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| scal | 22 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| sort8 | 224 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| spark_cfldt | 5.13 ms | 0.95 [0.80, 1.05] n=6 | 1.02 [0.80, 1.10] n=19 | 1.06 [0.80, 1.36] n=20 | 1.03 [0.80, 1.08] n=20 | 1.15 [1.03, 1.65] n=18 | 1.01 [0.80, 1.07] n=18 | 0.73 [0.63, 0.80] n=3 | 0.90 [0.80, 1.02] n=8 | 0.92 [0.52, 1.04] n=18 | 1.05 [1.02, 1.08] n=20 | 1.06 [1.04, 1.10] n=20 | 1.06 [0.80, 1.46] n=20 | 1.41 [0.52, 1.81] n=20 | 1.06 [1.04, 1.08] n=20 | 1.00 [0.80, 1.07] n=18 | 1.00 [0.80, 1.07] n=20 |
| spark_faceflux | 212 ms | - | 0.65 [0.21, 1.09] n=8 | - | 0.55 [0.40, 0.68] n=7 | 0.53 [0.29, 0.84] n=18 | - | - | - | - | 0.50 [0.24, 0.78] n=18 | 0.71 [0.41, 1.62] n=17 | 0.76 [0.60, 0.89] n=11 | 0.86 [0.42, 2.28] n=20 | 0.72 [0.42, 1.06] n=20 | 0.47 [0.47, 0.47] n=1 | 0.69 [0.61, 0.79] n=5 |
| spark_flattening | 17.9 ms | 0.94 [0.83, 1.18] n=7 | 1.29 [0.82, 2.55] n=17 | 1.36 [0.80, 3.22] n=19 | 1.64 [0.83, 2.88] n=20 | 2.13 [0.91, 3.19] n=20 | 1.53 [1.02, 2.53] n=10 | - | 0.80 [0.70, 0.91] n=2 | 0.85 [0.48, 1.04] n=12 | 1.62 [1.04, 2.37] n=20 | 1.99 [0.90, 2.89] n=20 | 2.62 [0.92, 3.59] n=20 | 3.42 [2.53, 4.24] n=20 | 1.21 [0.90, 2.63] n=20 | 1.21 [0.72, 2.44] n=14 | 1.22 [0.63, 3.06] n=15 |
| spark_riemann | 29.7 ms | - | 0.87 [0.55, 1.06] n=19 | 0.95 [0.81, 1.17] n=14 | 0.79 [0.57, 1.01] n=20 | 0.88 [0.73, 1.10] n=19 | - | - | - | 0.73 [0.73, 0.73] n=1 | 0.73 [0.51, 0.95] n=20 | 1.02 [0.95, 1.09] n=20 | 0.92 [0.74, 1.14] n=19 | 0.94 [0.71, 1.09] n=20 | 1.00 [0.86, 1.16] n=20 | 0.68 [0.50, 0.86] n=15 | 0.75 [0.53, 0.93] n=20 |
| spark_rkupdate | 12.8 ms | 0.94 [0.85, 1.05] n=4 | 1.17 [0.64, 1.60] n=18 | 1.27 [0.81, 1.87] n=15 | 1.03 [0.79, 1.75] n=20 | 1.34 [0.74, 1.74] n=20 | 1.10 [0.83, 1.42] n=10 | - | 0.71 [0.68, 0.72] n=3 | 0.71 [0.58, 0.88] n=14 | 1.01 [0.74, 1.35] n=20 | 1.04 [0.83, 1.52] n=20 | 1.55 [0.95, 1.93] n=20 | 1.54 [0.99, 1.96] n=20 | 1.00 [0.76, 1.34] n=20 | 0.99 [0.76, 1.24] n=17 | 1.02 [0.79, 1.37] n=20 |
| spark_shockdetect | 14.1 ms | 1.29 [0.45, 3.42] n=6 | 1.18 [0.42, 3.74] n=15 | 1.45 [0.92, 3.38] n=18 | 1.95 [0.98, 3.71] n=20 | 1.97 [0.99, 3.65] n=20 | 1.43 [0.99, 2.60] n=13 | - | 1.44 [1.00, 2.97] n=3 | 1.56 [0.81, 3.48] n=5 | 1.38 [0.93, 3.61] n=16 | 1.38 [0.98, 2.62] n=19 | 2.55 [0.99, 3.71] n=20 | 2.56 [1.65, 3.73] n=20 | 1.27 [0.89, 2.59] n=20 | 1.17 [0.95, 3.50] n=13 | 1.16 [0.38, 2.93] n=17 |
| spark_weno | 153 ms | - | 0.89 [0.33, 2.73] n=15 | 1.42 [0.53, 3.53] n=8 | 0.71 [0.34, 3.62] n=20 | 1.30 [0.42, 3.57] n=20 | 0.60 [0.45, 0.84] n=3 | - | - | 0.42 [0.35, 0.50] n=6 | 0.70 [0.51, 0.85] n=20 | 0.84 [0.66, 2.75] n=20 | 1.07 [0.74, 3.80] n=20 | 2.98 [0.84, 3.84] n=20 | 0.90 [0.74, 1.11] n=20 | 0.50 [0.30, 0.71] n=18 | 0.54 [0.33, 1.03] n=20 |
| spmv | 49.6 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| syrk | 506 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmm | 1.13e+03 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |
| trmv | 8.73 ms | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - | - |

