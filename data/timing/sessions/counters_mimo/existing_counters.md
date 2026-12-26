# Existing counters (results/perf, perf_lib), per call

Counters: cycles, instructions, branch misses (PERF_COUNT_HW_BRANCH_MISSES), L1D read misses (HW_CACHE L1D read miss), L2 misses (PERF_COUNT_HW_CACHE_MISSES = Zen 2 event 0x64 umask 0x09, demand data-cache read and instruction-fetch L2 misses; no prefetches). User mode only.

## small

| kernel | program | role | ms/call | speedup vs gcc-O2-v3 | instructions | IPC | branch misses | L1D misses | L2 misses |
|---|---|---|---|---|---|---|---|---|---|
| 2mm | MiMo-V2.6-Pro-RL | best | 0.0411 | 11.35 | 5.858e+05 | 4.32 | 36 | 2.051e+04 | 35 |
| 2mm | MiMo-V2.6-Pro-RL | median | 0.102 | 4.57 | 1.68e+06 | 4.99 | 133 | 5.855e+04 | 10 |
| 3mm | MiMo-V2.6-Pro-RL | best | 0.05967 | 11.82 | 8.995e+05 | 4.56 | 56 | 3.165e+04 | 376 |
| 3mm | MiMo-V2.6-Pro-RL | median | 0.09247 | 7.63 | 1.232e+06 | 4.04 | 270 | 9.826e+04 | 479 |
| sort8 | MiMo-V2.6-Pro-RL | best | 0.00477 | 21.53 | 3.406e+04 | 2.13 | 4 | 1042 | 0 |
| sort8 | MiMo-V2.6-Pro-RL | median | 0.0113 | 9.09 | 9.755e+04 | 2.60 | 4 | 1040 | 0 |
| bicg | MiMo-V2.6-Pro-RL | best | 0.002571 | 20.21 | 2.972e+04 | 3.50 | 1.235 | 1872 | 0 |
| bicg | MiMo-V2.6-Pro-RL | median | 0.002837 | 18.32 | 4.004e+04 | 4.27 | 1.308 | 1900 | 0 |
| dot | MiMo-V2.6-Pro-RL | best | 0.001253 | 5.94 | 1.234e+04 | 2.96 | 1.304 | 2061 | 0.6087 |
| dot | MiMo-V2.6-Pro-RL | median | 0.001253 | 5.94 | 8757 | 2.11 | 1.19 | 2062 | 0.09524 |
| gemm | MiMo-V2.6-Pro-RL | best | 0.05703 | 7.78 | 8.019e+05 | 4.26 | 31 | 1.597e+04 | 112 |
| gemm | MiMo-V2.6-Pro-RL | median | 0.09869 | 4.50 | 1.552e+06 | 4.76 | 100 | 1.068e+05 | 58 |
| syrk | MiMo-V2.6-Pro-RL | best | 0.03459 | 5.57 | 4.08e+05 | 3.57 | 150 | 3.278e+04 | 1.5 |
| syrk | MiMo-V2.6-Pro-RL | median | 0.04969 | 3.88 | 6.247e+05 | 3.81 | 95.5 | 3.258e+04 | 1.5 |
| trmm | MiMo-V2.6-Pro-RL | best | 0.03558 | 11.78 | 2.824e+05 | 2.40 | 336 | 1.981e+04 | 7 |
| trmm | MiMo-V2.6-Pro-RL | median | 0.0603 | 6.95 | 7.782e+05 | 3.91 | 98 | 5.563e+04 | 17 |
| 2mm | gcc-O2-v3 | baseline | 0.4665 | 1.00 | 5.128e+06 | 3.36 | 134.5 | 6.286e+04 | 120.5 |
| 2mm | gcc-O3-native | baseline | 0.4681 | 1.00 | 5.128e+06 | 3.36 | 137.5 | 6.281e+04 | 145.5 |
| 2mm | gcc-O3-native-fastmath | baseline | 0.4673 | 1.00 | 5.4e+06 | 3.53 | 133.5 | 6.429e+04 | 112.5 |
| 2mm | clang-O3-native | baseline | 0.7349 | 0.63 | 4.476e+06 | 1.87 | 4682 | 7.03e+04 | 180.5 |
| 2mm | openblas | baseline | 0.03487 | 13.36 | 3.829e+05 | 3.32 | 24 | 1.674e+04 | 260 |
| 3mm | gcc-O2-v3 | baseline | 0.7054 | 1.00 | 7.957e+06 | 3.46 | 211 | 1.049e+05 | 308 |
| 3mm | gcc-O3-native | baseline | 0.7082 | 1.00 | 7.957e+06 | 3.45 | 211 | 1.056e+05 | 338.5 |
| 3mm | gcc-O3-native-fastmath | baseline | 0.7082 | 1.00 | 7.957e+06 | 3.45 | 211 | 1.056e+05 | 338.5 |
| 3mm | clang-O3-native | baseline | 1.117 | 0.63 | 6.948e+06 | 1.93 | 4953 | 1.049e+05 | 328.5 |
| 3mm | openblas | baseline | 0.05367 | 13.10 | 5.76e+05 | 3.25 | 35 | 2.554e+04 | 1149 |
| sort8 | gcc-O2-v3 | baseline | 0.1027 | 1.00 | 2.434e+05 | 0.72 | 9060 | 1036 | 0 |
| sort8 | gcc-O3-native | baseline | 0.1027 | 1.00 | 2.434e+05 | 0.72 | 9060 | 1036 | 0 |
| sort8 | gcc-O3-native-fastmath | baseline | 0.1027 | 1.00 | 2.434e+05 | 0.72 | 9060 | 1036 | 0 |
| sort8 | clang-O3-native | baseline | 0.01928 | 5.33 | 9.34e+04 | 1.47 | 648.5 | 1040 | 0 |
| bicg | gcc-O2-v3 | baseline | 0.05197 | 1.00 | 1.589e+05 | 0.93 | 115 | 1851 | 0 |
| bicg | gcc-O3-native | baseline | 0.05197 | 1.00 | 1.589e+05 | 0.93 | 114.5 | 1850 | 0 |
| bicg | gcc-O3-native-fastmath | baseline | 0.05197 | 1.00 | 1.589e+05 | 0.93 | 114.5 | 1850 | 0 |
| bicg | clang-O3-native | baseline | 0.05162 | 1.01 | 1.585e+05 | 0.93 | 114.5 | 1872 | 0 |
| bicg | openblas | baseline | 0.00314 | 16.55 | 2.46e+04 | 2.37 | 3.308 | 3882 | 0 |
| dot | gcc-O2-v3 | baseline | 0.007445 | 1.00 | 4.922e+04 | 2.00 | 1.714 | 2063 | 0 |
| dot | gcc-O3-native | baseline | 0.007427 | 1.00 | 2.465e+04 | 1.00 | 1.643 | 2062 | 0 |
| dot | gcc-O3-native-fastmath | baseline | 0.001863 | 3.99 | 1.234e+04 | 2.00 | 1.173 | 2061 | 0 |
| dot | clang-O3-native | baseline | 0.0124 | 0.60 | 4.105e+04 | 1.00 | 2.125 | 2064 | 0.625 |
| dot | openblas | baseline | 0.001257 | 5.92 | 5749 | 1.38 | 1.148 | 2068 | 0 |
| gemm | gcc-O2-v3 | baseline | 0.4436 | 1.00 | 7.006e+06 | 4.84 | 7972 | 1.07e+05 | 65 |
| gemm | gcc-O3-native | baseline | 0.1021 | 4.35 | 1.539e+06 | 4.56 | 100 | 1.074e+05 | 92 |
| gemm | gcc-O3-native-fastmath | baseline | 0.1021 | 4.35 | 1.539e+06 | 4.56 | 100 | 1.074e+05 | 92 |
| gemm | clang-O3-native | baseline | 0.1085 | 4.09 | 9.49e+05 | 2.65 | 100 | 1.074e+05 | 79.5 |
| gemm | openblas | baseline | 0.04241 | 11.29 | 4.969e+05 | 3.55 | 15 | 1.933e+04 | 443 |
| syrk | gcc-O2-v3 | baseline | 0.1926 | 1.00 | 3.066e+06 | 4.83 | 2256 | 3.406e+04 | 9.5 |
| syrk | gcc-O3-native | baseline | 0.107 | 1.80 | 1.463e+06 | 4.14 | 128 | 3.352e+04 | 11 |
| syrk | gcc-O3-native-fastmath | baseline | 0.107 | 1.80 | 1.463e+06 | 4.14 | 128 | 3.352e+04 | 11 |
| syrk | clang-O3-native | baseline | 0.2517 | 0.77 | 3.099e+06 | 3.75 | 1602 | 3.488e+04 | 7 |
| syrk | openblas | baseline | 0.02627 | 7.29 | 2.728e+05 | 3.14 | 14.5 | 1.132e+04 | 112 |
| trmm | gcc-O2-v3 | baseline | 0.419 | 1.00 | 4.769e+06 | 3.47 | 1.007e+04 | 1.157e+05 | 26 |
| trmm | gcc-O3-native | baseline | 0.403 | 1.04 | 4.759e+06 | 3.60 | 5900 | 1.119e+05 | 27.5 |
| trmm | gcc-O3-native-fastmath | baseline | 0.403 | 1.04 | 4.759e+06 | 3.60 | 5900 | 1.119e+05 | 27.5 |
| trmm | clang-O3-native | baseline | 0.5744 | 0.73 | 3.694e+06 | 1.96 | 6238 | 1.249e+05 | 64.5 |
| trmm | openblas | baseline | 0.04029 | 9.62 | 4.029e+05 | 3.02 | 118 | 1.801e+04 | 359 |


## large

| kernel | program | role | ms/call | speedup vs gcc-O2-v3 | instructions | IPC | branch misses | L1D misses | L2 misses |
|---|---|---|---|---|---|---|---|---|---|
| 2mm | MiMo-V2.6-Pro-RL | best | 95.36 | 11.18 | 1.028e+09 | 3.34 | 4.592e+04 | 7.676e+07 | 1.236e+07 |
| 2mm | MiMo-V2.6-Pro-RL | median | 198.1 | 5.38 | 2.734e+09 | 4.27 | 1.283e+06 | 1.451e+08 | 3.543e+06 |
| 3mm | MiMo-V2.6-Pro-RL | best | 90.69 | 12.39 | 1.093e+09 | 3.71 | 5.893e+04 | 6.13e+07 | 7.306e+06 |
| 3mm | MiMo-V2.6-Pro-RL | median | 151.3 | 7.43 | 1.344e+09 | 2.75 | 1.099e+05 | 1.753e+08 | 6.524e+07 |
| sort8 | MiMo-V2.6-Pro-RL | best | 12.43 | 17.92 | 6.921e+07 | 1.73 | 19 | 2.098e+06 | 3.745e+04 |
| sort8 | MiMo-V2.6-Pro-RL | median | 24.38 | 9.13 | 1.992e+08 | 2.55 | 33 | 2.098e+06 | 6024 |
| bicg | MiMo-V2.6-Pro-RL | best | 8.404 | 7.68 | 2.709e+07 | 1.00 | 3818 | 6.036e+06 | 6.433e+04 |
| bicg | MiMo-V2.6-Pro-RL | median | 8.769 | 7.36 | 3.805e+07 | 1.34 | 3817 | 6.027e+06 | 7.115e+04 |
| dot | MiMo-V2.6-Pro-RL | best | 11.39 | 1.46 | 2.517e+07 | 0.69 | 19 | 4.195e+06 | 3.299e+05 |
| dot | MiMo-V2.6-Pro-RL | median | 12.06 | 1.38 | 1.783e+07 | 0.46 | 19 | 4.195e+06 | 5.084e+05 |
| gemm | MiMo-V2.6-Pro-RL | best | 74.26 | 6.54 | 9.034e+08 | 3.79 | 3.548e+04 | 6.363e+07 | 1.392e+06 |
| gemm | MiMo-V2.6-Pro-RL | median | 143.1 | 3.39 | 1.627e+09 | 3.53 | 9.022e+05 | 1.283e+08 | 8.794e+06 |
| syrk | MiMo-V2.6-Pro-RL | best | 83.9 | 6.00 | 6.635e+08 | 2.45 | 1.845e+05 | 1.102e+08 | 8.874e+06 |
| syrk | MiMo-V2.6-Pro-RL | median | 96.22 | 5.23 | 1.008e+09 | 3.24 | 7.219e+05 | 9.26e+07 | 2.48e+06 |
| trmm | MiMo-V2.6-Pro-RL | best | 107.3 | 10.55 | 4.478e+08 | 1.29 | 5.041e+04 | 1.645e+08 | 1.204e+07 |
| trmm | MiMo-V2.6-Pro-RL | median | 146.1 | 7.75 | 1.298e+09 | 2.73 | 7.208e+05 | 1.241e+08 | 5.028e+06 |
| 2mm | gcc-O2-v3 | baseline | 1066 | 1.00 | 8.992e+09 | 2.62 | 1.403e+06 | 1.269e+09 | 1.602e+07 |
| 2mm | gcc-O3-native | baseline | 1068 | 1.00 | 8.992e+09 | 2.62 | 1.403e+06 | 1.27e+09 | 1.645e+07 |
| 2mm | gcc-O3-native-fastmath | baseline | 1071 | 1.00 | 9.504e+09 | 2.76 | 1.403e+06 | 1.27e+09 | 1.585e+07 |
| 2mm | clang-O3-native | baseline | 1726 | 0.62 | 7.867e+09 | 1.42 | 1.403e+06 | 1.273e+09 | 5.123e+07 |
| 2mm | openblas | baseline | 49.44 | 21.57 | 5.448e+08 | 3.42 | 6532 | 2.975e+07 | 9.86e+05 |
| 3mm | gcc-O2-v3 | baseline | 1123 | 1.00 | 9.373e+09 | 2.59 | 1.688e+06 | 1.249e+09 | 8.054e+07 |
| 3mm | gcc-O3-native | baseline | 1124 | 1.00 | 9.373e+09 | 2.60 | 1.689e+06 | 1.248e+09 | 8.236e+07 |
| 3mm | gcc-O3-native-fastmath | baseline | 1124 | 1.00 | 9.373e+09 | 2.60 | 1.689e+06 | 1.248e+09 | 8.236e+07 |
| 3mm | clang-O3-native | baseline | 1789 | 0.63 | 8.2e+09 | 1.43 | 1.689e+06 | 1.253e+09 | 2.502e+07 |
| 3mm | openblas | baseline | 52.25 | 21.50 | 5.684e+08 | 3.38 | 8067 | 2.988e+07 | 1.05e+06 |
| sort8 | gcc-O2-v3 | baseline | 222.7 | 1.00 | 4.976e+08 | 0.69 | 1.951e+07 | 2.1e+06 | 1.548e+04 |
| sort8 | gcc-O3-native | baseline | 222.7 | 1.00 | 4.976e+08 | 0.69 | 1.951e+07 | 2.1e+06 | 1.548e+04 |
| sort8 | gcc-O3-native-fastmath | baseline | 222.7 | 1.00 | 4.976e+08 | 0.69 | 1.951e+07 | 2.1e+06 | 1.548e+04 |
| sort8 | clang-O3-native | baseline | 115.4 | 1.93 | 1.906e+08 | 0.51 | 1.512e+07 | 2.099e+06 | 1.329e+04 |
| bicg | gcc-O2-v3 | baseline | 64.55 | 1.00 | 1.756e+08 | 0.85 | 3878 | 6.015e+06 | 1.97e+04 |
| bicg | gcc-O3-native | baseline | 64.76 | 1.00 | 1.756e+08 | 0.85 | 3879 | 6.014e+06 | 2.059e+04 |
| bicg | gcc-O3-native-fastmath | baseline | 64.76 | 1.00 | 1.756e+08 | 0.85 | 3879 | 6.014e+06 | 2.059e+04 |
| bicg | clang-O3-native | baseline | 64.23 | 1.01 | 1.756e+08 | 0.85 | 3884 | 6.017e+06 | 3.717e+04 |
| bicg | openblas | baseline | 11.04 | 5.86 | 2.172e+07 | 0.62 | 3913 | 5.09e+06 | 4.309e+05 |
| dot | gcc-O2-v3 | baseline | 16.62 | 1.00 | 1.007e+08 | 1.88 | 24 | 4.195e+06 | 7038 |
| dot | gcc-O3-native | baseline | 16.79 | 0.99 | 5.033e+07 | 0.94 | 23.5 | 4.195e+06 | 2.013e+04 |
| dot | gcc-O3-native-fastmath | baseline | 11.2 | 1.48 | 2.517e+07 | 0.71 | 19 | 4.195e+06 | 2.335e+05 |
| dot | clang-O3-native | baseline | 27.78 | 0.60 | 8.389e+07 | 0.94 | 38 | 4.195e+06 | 7946 |
| dot | openblas | baseline | 12.2 | 1.37 | 1.153e+07 | 0.30 | 20 | 4.196e+06 | 5.045e+05 |
| gemm | gcc-O2-v3 | baseline | 485.8 | 1.00 | 7.934e+09 | 5.08 | 9.025e+05 | 1.283e+08 | 2.718e+06 |
| gemm | gcc-O3-native | baseline | 148.5 | 3.27 | 1.513e+09 | 3.16 | 9.022e+05 | 1.285e+08 | 1.018e+07 |
| gemm | gcc-O3-native-fastmath | baseline | 148.5 | 3.27 | 1.513e+09 | 3.16 | 9.022e+05 | 1.285e+08 | 1.018e+07 |
| gemm | clang-O3-native | baseline | 142.1 | 3.42 | 9.593e+08 | 2.09 | 3.289e+04 | 1.283e+08 | 4.775e+06 |
| gemm | openblas | baseline | 43.35 | 11.31 | 4.809e+08 | 3.45 | 5253 | 2.508e+07 | 8.248e+05 |
| syrk | gcc-O2-v3 | baseline | 503.2 | 1.00 | 5.778e+09 | 3.57 | 1.125e+06 | 6.968e+08 | 7.355e+07 |
| syrk | gcc-O3-native | baseline | 462.9 | 1.09 | 2.05e+09 | 1.37 | 8.604e+05 | 6.913e+08 | 2.029e+07 |
| syrk | gcc-O3-native-fastmath | baseline | 462.9 | 1.09 | 2.05e+09 | 1.37 | 8.604e+05 | 6.913e+08 | 2.029e+07 |
| syrk | clang-O3-native | baseline | 530.8 | 0.95 | 5.782e+09 | 3.39 | 1.121e+06 | 7.067e+08 | 1.202e+07 |
| syrk | openblas | baseline | 38.56 | 13.09 | 3.847e+08 | 3.10 | 6203 | 1.598e+07 | 6.705e+05 |
| trmm | gcc-O2-v3 | baseline | 1132 | 1.00 | 8.442e+09 | 2.32 | 1.457e+06 | 1.744e+09 | 8.204e+07 |
| trmm | gcc-O3-native | baseline | 1131 | 1.00 | 8.44e+09 | 2.32 | 1.456e+06 | 1.744e+09 | 8.064e+07 |
| trmm | gcc-O3-native-fastmath | baseline | 1131 | 1.00 | 8.44e+09 | 2.32 | 1.456e+06 | 1.744e+09 | 8.064e+07 |
| trmm | clang-O3-native | baseline | 1428 | 0.79 | 6.564e+09 | 1.43 | 1.457e+06 | 1.751e+09 | 8.279e+07 |
| trmm | openblas | baseline | 45.21 | 25.01 | 4.747e+08 | 3.27 | 3.91e+04 | 2.35e+07 | 1.325e+06 |


