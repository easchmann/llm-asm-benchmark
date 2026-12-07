# Existing counters (results/perf, perf_lib), per call

Counters: cycles, instructions, branch misses (PERF_COUNT_HW_BRANCH_MISSES), L1D read misses (HW_CACHE L1D read miss), L2 misses (PERF_COUNT_HW_CACHE_MISSES = Zen 2 event 0x64 umask 0x09, demand data-cache read and instruction-fetch L2 misses; no prefetches). User mode only.

## small

| kernel | program | role | ms/call | speedup vs gcc-O2-v3 | instructions | IPC | branch misses | L1D misses | L2 misses |
|---|---|---|---|---|---|---|---|---|---|
| 2mm | Claude Opus 5 | best | 0.03852 | 12.11 | 5.453e+05 | 4.29 | 23.5 | 1.157e+04 | 18.5 |
| 2mm | Claude Opus 5 | median | 0.07897 | 5.91 | 9.304e+05 | 3.57 | 133 | 5.854e+04 | 10 |
| 3mm | Claude Opus 5 | best | 0.04738 | 14.89 | 5.601e+05 | 3.58 | 95.5 | 3.209e+04 | 223.5 |
| 3mm | Claude Opus 5 | median | 0.0665 | 10.61 | 9.175e+05 | 4.18 | 88 | 2.65e+04 | 603 |
| sort8 | Claude Opus 5 | best | 0.005 | 20.54 | 2.817e+04 | 1.68 | 4 | 1045 | 0 |
| sort8 | Claude Opus 5 | median | 0.006 | 17.12 | 2.792e+04 | 1.39 | 4 | 1047 | 0 |
| bicg | Claude Opus 5 | best | 0.002053 | 25.32 | 2.905e+04 | 4.28 | 1.222 | 1850 | 0.2222 |
| bicg | Claude Opus 5 | median | 0.00246 | 21.13 | 3.066e+04 | 3.77 | 1.222 | 1892 | 0 |
| dot | Claude Opus 5 | best | 0.001253 | 5.94 | 7732 | 1.87 | 1.167 | 2061 | 0 |
| dot | Claude Opus 5 | median | 0.001255 | 5.93 | 7733 | 1.86 | 1.179 | 2063 | 1.25 |
| gemm | Claude Opus 5 | best | 0.04493 | 9.87 | 5.129e+05 | 3.46 | 340.5 | 3.186e+04 | 79 |
| gemm | Claude Opus 5 | median | 0.06897 | 6.43 | 7.571e+05 | 3.32 | 103 | 1.096e+05 | 100 |
| syrk | Claude Opus 5 | best | 0.02702 | 7.13 | 3.422e+05 | 3.83 | 96.5 | 1.592e+04 | 3 |
| syrk | Claude Opus 5 | median | 0.03101 | 6.21 | 3.504e+05 | 3.42 | 156.5 | 3.27e+04 | 2.5 |
| trmm | Claude Opus 5 | best | 0.03398 | 12.33 | 4.635e+05 | 4.12 | 293 | 8887 | 6 |
| trmm | Claude Opus 5 | median | 0.04453 | 9.41 | 4.327e+05 | 2.94 | 698 | 6.611e+04 | 5 |
| 2mm | Claude Opus 5.5 | best | 0.07335 | 6.36 | 1.2e+06 | 4.95 | 133 | 5.848e+04 | 99 |
| 2mm | Claude Opus 5.5 | median | 0.09865 | 4.73 | 1.201e+06 | 3.69 | 133 | 5.873e+04 | 9 |
| 3mm | Claude Opus 5.5 | best | 0.1163 | 6.07 | 1.862e+06 | 4.85 | 206 | 1.009e+05 | 115 |
| 3mm | Claude Opus 5.5 | median | 0.1465 | 4.82 | 1.861e+06 | 4.02 | 206 | 1.008e+05 | 154 |
| sort8 | Claude Opus 5.5 | best | 0.01058 | 9.71 | 9.755e+04 | 2.77 | 4 | 1040 | 1 |
| sort8 | Claude Opus 5.5 | median | 0.01076 | 9.55 | 9.755e+04 | 2.73 | 4 | 1040 | 0 |
| bicg | Claude Opus 5.5 | best | 0.002423 | 21.45 | 3.3e+04 | 4.12 | 1.222 | 1897 | 0 |
| bicg | Claude Opus 5.5 | median | 0.0029 | 17.92 | 3.572e+04 | 3.73 | 1.267 | 1879 | 0 |
| dot | Claude Opus 5.5 | best | 0.001254 | 5.94 | 7733 | 1.87 | 1.192 | 2064 | 0 |
| dot | Claude Opus 5.5 | median | 0.001252 | 5.94 | 7732 | 1.87 | 1.172 | 2060 | 0 |
| gemm | Claude Opus 5.5 | best | 0.09808 | 4.52 | 1.39e+06 | 4.29 | 100 | 1.068e+05 | 64 |
| gemm | Claude Opus 5.5 | median | 0.09954 | 4.46 | 1.607e+06 | 4.89 | 100 | 1.068e+05 | 20 |
| syrk | Claude Opus 5.5 | best | 0.04329 | 4.45 | 5.735e+05 | 4.01 | 95.5 | 3.256e+04 | 0.5 |
| syrk | Claude Opus 5.5 | median | 0.07013 | 2.75 | 7.413e+05 | 3.20 | 98 | 3.254e+04 | 1 |
| trmm | Claude Opus 5.5 | best | 0.06698 | 6.26 | 1.094e+06 | 4.94 | 98 | 5.885e+04 | 19 |
| trmm | Claude Opus 5.5 | median | 0.08956 | 4.68 | 9.666e+05 | 3.27 | 98 | 5.886e+04 | 39 |
| 2mm | Kimi-K3 | best | 0.05553 | 8.40 | 7.75e+05 | 4.22 | 198 | 6.352e+04 | 60 |
| 2mm | Kimi-K3 | median | 0.1108 | 4.21 | 1.509e+06 | 4.13 | 139 | 5.883e+04 | 49 |
| 3mm | Kimi-K3 | best | 0.0756 | 9.33 | 8.358e+05 | 3.35 | 277 | 1.104e+05 | 259 |
| 3mm | Kimi-K3 | median | 0.1682 | 4.19 | 2.098e+06 | 3.78 | 206 | 1.015e+05 | 107 |
| sort8 | Kimi-K3 | best | 0.01061 | 9.68 | 9.754e+04 | 2.77 | 4 | 1044 | 0 |
| sort8 | Kimi-K3 | median | 0.01075 | 9.55 | 9.755e+04 | 2.73 | 4 | 1040 | 0 |
| bicg | Kimi-K3 | best | 0.002654 | 19.59 | 3.256e+04 | 3.71 | 1.235 | 1878 | 0 |
| bicg | Kimi-K3 | median | 0.002958 | 17.57 | 3.572e+04 | 3.65 | 1.267 | 1846 | 0 |
| dot | Kimi-K3 | best | 0.001254 | 5.94 | 1.131e+04 | 2.73 | 1.217 | 2062 | 0 |
| dot | Kimi-K3 | median | 0.001253 | 5.94 | 7738 | 1.87 | 1.208 | 2061 | 0 |
| gemm | Kimi-K3 | best | 0.05635 | 7.87 | 8.282e+05 | 4.45 | 51 | 3.026e+04 | 35 |
| gemm | Kimi-K3 | median | 0.1125 | 3.94 | 1.856e+06 | 5.00 | 100 | 1.072e+05 | 141 |
| syrk | Kimi-K3 | best | 0.03068 | 6.28 | 3.791e+05 | 3.74 | 164.5 | 3.274e+04 | 9.5 |
| syrk | Kimi-K3 | median | 0.0625 | 3.08 | 8.392e+05 | 4.06 | 98 | 3.256e+04 | 17 |
| trmm | Kimi-K3 | best | 0.04491 | 9.33 | 4.315e+05 | 2.91 | 737 | 6.632e+04 | 57 |
| trmm | Kimi-K3 | median | 0.09064 | 4.62 | 1.499e+06 | 5.01 | 98 | 5.891e+04 | 3 |
| 2mm | Kimi-K3.1-Pro | best | 0.0505 | 9.24 | 5.517e+05 | 3.31 | 388 | 7.13e+04 | 22 |
| 2mm | Kimi-K3.1-Pro | median | 0.1135 | 4.11 | 1.515e+06 | 4.04 | 133 | 5.896e+04 | 24 |
| 3mm | Kimi-K3.1-Pro | best | 0.07585 | 9.30 | 8.375e+05 | 3.34 | 206 | 1.095e+05 | 255 |
| 3mm | Kimi-K3.1-Pro | median | 0.1675 | 4.21 | 2.138e+06 | 3.87 | 4238 | 1.01e+05 | 133 |
| sort8 | Kimi-K3.1-Pro | best | 0.009811 | 10.47 | 5.147e+04 | 1.58 | 4 | 1040 | 0 |
| sort8 | Kimi-K3.1-Pro | median | 0.01075 | 9.56 | 9.755e+04 | 2.73 | 4 | 1040 | 0 |
| bicg | Kimi-K3.1-Pro | best | 0.002456 | 21.16 | 3.283e+04 | 4.04 | 1.235 | 1863 | 0 |
| bicg | Kimi-K3.1-Pro | median | 0.002984 | 17.42 | 4.378e+04 | 4.44 | 1.267 | 1830 | 0 |
| dot | Kimi-K3.1-Pro | best | 0.001253 | 5.94 | 1.08e+04 | 2.61 | 1.138 | 2062 | 0 |
| dot | Kimi-K3.1-Pro | median | 0.001254 | 5.94 | 8248 | 1.99 | 1.2 | 2062 | 0 |
| gemm | Kimi-K3.1-Pro | best | 0.06795 | 6.53 | 7.233e+05 | 3.22 | 100 | 1.12e+05 | 43 |
| gemm | Kimi-K3.1-Pro | median | 0.1423 | 3.12 | 2.496e+06 | 5.31 | 102 | 1.069e+05 | 71 |
| syrk | Kimi-K3.1-Pro | best | 0.02984 | 6.45 | 3.749e+05 | 3.81 | 158.5 | 3.32e+04 | 3 |
| syrk | Kimi-K3.1-Pro | median | 0.06338 | 3.04 | 8.538e+05 | 4.08 | 98 | 3.264e+04 | 2 |
| trmm | Kimi-K3.1-Pro | best | 0.04334 | 9.67 | 4.335e+05 | 3.03 | 377 | 6.48e+04 | 1 |
| trmm | Kimi-K3.1-Pro | median | 0.09173 | 4.57 | 1.225e+06 | 4.04 | 98 | 5.883e+04 | 24 |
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
| 2mm | Claude Opus 5 | best | 80.53 | 13.24 | 9.608e+08 | 3.71 | 4.794e+04 | 7.89e+07 | 2.533e+06 |
| 2mm | Claude Opus 5 | median | 168.2 | 6.34 | 1.429e+09 | 2.63 | 1.859e+04 | 1.447e+08 | 4.096e+06 |
| 3mm | Claude Opus 5 | best | 67.39 | 16.67 | 6.611e+08 | 3.03 | 5.69e+04 | 5.839e+07 | 6.691e+06 |
| 3mm | Claude Opus 5 | median | 84.95 | 13.22 | 1.065e+09 | 3.91 | 5.972e+04 | 5.852e+07 | 2.119e+06 |
| sort8 | Claude Opus 5 | best | 11.74 | 18.96 | 5.715e+07 | 1.52 | 19 | 2.098e+06 | 2.628e+04 |
| sort8 | Claude Opus 5 | median | 12.96 | 17.18 | 5.662e+07 | 1.36 | 21 | 2.098e+06 | 3.122e+04 |
| bicg | Claude Opus 5 | best | 5.108 | 12.64 | 2.897e+07 | 1.79 | 963 | 3.033e+06 | 9.307e+04 |
| bicg | Claude Opus 5 | median | 8.439 | 7.65 | 3e+07 | 1.11 | 3818 | 6.034e+06 | 6.264e+04 |
| dot | Claude Opus 5 | best | 11.97 | 1.39 | 1.573e+07 | 0.41 | 21 | 4.195e+06 | 4.02e+05 |
| dot | Claude Opus 5 | median | 12.07 | 1.38 | 1.573e+07 | 0.41 | 23 | 4.195e+06 | 4.582e+05 |
| gemm | Claude Opus 5 | best | 52.6 | 9.24 | 5.718e+08 | 3.37 | 2.681e+05 | 3.623e+07 | 6.702e+05 |
| gemm | Claude Opus 5 | median | 119.3 | 4.07 | 8.108e+08 | 2.10 | 2.272e+05 | 1.549e+08 | 1.529e+07 |
| syrk | Claude Opus 5 | best | 46.44 | 10.84 | 5.707e+08 | 3.82 | 1.192e+05 | 6.944e+07 | 5.643e+05 |
| syrk | Claude Opus 5 | median | 85.51 | 5.88 | 5.51e+08 | 2.00 | 1.843e+05 | 1.094e+08 | 1.333e+07 |
| trmm | Claude Opus 5 | best | 68.91 | 16.43 | 7.673e+08 | 3.46 | 6.044e+04 | 7.328e+07 | 4.556e+06 |
| trmm | Claude Opus 5 | median | 142.2 | 7.96 | 7.648e+08 | 1.67 | 9.336e+04 | 2.09e+08 | 1.089e+08 |
| 2mm | Claude Opus 5.5 | best | 175.1 | 6.09 | 1.987e+09 | 3.50 | 1.284e+06 | 1.449e+08 | 7.838e+06 |
| 2mm | Claude Opus 5.5 | median | 192.9 | 5.53 | 1.986e+09 | 3.19 | 1.284e+06 | 1.446e+08 | 4.356e+06 |
| 3mm | Claude Opus 5.5 | best | 177.7 | 6.32 | 2.07e+09 | 3.60 | 1.495e+06 | 1.504e+08 | 6.545e+06 |
| 3mm | Claude Opus 5.5 | median | 190.5 | 5.90 | 2.069e+09 | 3.38 | 1.495e+06 | 1.503e+08 | 5.145e+06 |
| sort8 | Claude Opus 5.5 | best | 22.54 | 9.88 | 1.992e+08 | 2.75 | 29 | 2.098e+06 | 3030 |
| sort8 | Claude Opus 5.5 | median | 22.88 | 9.73 | 1.992e+08 | 2.71 | 29 | 2.098e+06 | 3488 |
| bicg | Claude Opus 5.5 | best | 8.43 | 7.66 | 3.201e+07 | 1.18 | 3819 | 6.041e+06 | 6.265e+04 |
| bicg | Claude Opus 5.5 | median | 7.856 | 8.22 | 3.598e+07 | 1.43 | 3818 | 6.057e+06 | 4.224e+04 |
| dot | Claude Opus 5.5 | best | 11.99 | 1.39 | 1.573e+07 | 0.41 | 21 | 4.195e+06 | 4.616e+05 |
| dot | Claude Opus 5.5 | median | 12.1 | 1.37 | 1.573e+07 | 0.41 | 21 | 4.195e+06 | 4.54e+05 |
| gemm | Claude Opus 5.5 | best | 141.6 | 3.43 | 1.496e+09 | 3.23 | 9.029e+05 | 1.281e+08 | 1.048e+07 |
| gemm | Claude Opus 5.5 | median | 146.5 | 3.32 | 1.744e+09 | 3.69 | 9.022e+05 | 1.28e+08 | 8.198e+06 |
| syrk | Claude Opus 5.5 | best | 89.53 | 5.62 | 9.173e+08 | 3.15 | 7.22e+05 | 9.268e+07 | 2.563e+06 |
| syrk | Claude Opus 5.5 | median | 164.9 | 3.05 | 1.275e+09 | 2.40 | 7.221e+05 | 9.24e+07 | 2.31e+06 |
| trmm | Claude Opus 5.5 | best | 148 | 7.65 | 1.881e+09 | 3.92 | 7.22e+05 | 1.228e+08 | 6.457e+06 |
| trmm | Claude Opus 5.5 | median | 166.7 | 6.79 | 1.648e+09 | 3.06 | 7.22e+05 | 1.223e+08 | 3.773e+06 |
| 2mm | Kimi-K3 | best | 166.3 | 6.41 | 1.308e+09 | 2.43 | 9.224e+04 | 2.143e+08 | 1.267e+08 |
| 2mm | Kimi-K3 | median | 205.3 | 5.19 | 2.548e+09 | 3.83 | 1.283e+06 | 1.457e+08 | 3.478e+06 |
| 3mm | Kimi-K3 | best | 146.9 | 7.65 | 9.624e+08 | 2.02 | 1.132e+05 | 1.829e+08 | 1.043e+08 |
| 3mm | Kimi-K3 | median | 202.3 | 5.55 | 2.362e+09 | 3.63 | 1.492e+06 | 1.505e+08 | 3.734e+06 |
| sort8 | Kimi-K3 | best | 22.52 | 9.89 | 1.992e+08 | 2.73 | 29 | 2.098e+06 | 3505 |
| sort8 | Kimi-K3 | median | 23.05 | 9.66 | 1.992e+08 | 2.70 | 30 | 2.098e+06 | 4116 |
| bicg | Kimi-K3 | best | 7.654 | 8.43 | 3.2e+07 | 1.31 | 3818 | 6.037e+06 | 5.198e+04 |
| bicg | Kimi-K3 | median | 7.906 | 8.16 | 3.598e+07 | 1.42 | 3817 | 6.067e+06 | 4e+04 |
| dot | Kimi-K3 | best | 11.48 | 1.45 | 2.307e+07 | 0.63 | 18 | 4.195e+06 | 3.359e+05 |
| dot | Kimi-K3 | median | 12.02 | 1.38 | 1.573e+07 | 0.41 | 19 | 4.195e+06 | 4.317e+05 |
| gemm | Kimi-K3 | best | 87.07 | 5.58 | 9.316e+08 | 3.31 | 3.486e+04 | 6.28e+07 | 1.159e+07 |
| gemm | Kimi-K3 | median | 155.4 | 3.13 | 1.995e+09 | 3.97 | 9.022e+05 | 1.283e+08 | 4.982e+06 |
| syrk | Kimi-K3 | best | 83.5 | 6.03 | 5.969e+08 | 2.20 | 1.842e+05 | 1.092e+08 | 1.33e+07 |
| syrk | Kimi-K3 | median | 164.3 | 3.06 | 1.456e+09 | 2.75 | 7.221e+05 | 9.243e+07 | 2.324e+06 |
| trmm | Kimi-K3 | best | 139.8 | 8.10 | 7.647e+08 | 1.70 | 9.343e+04 | 2.082e+08 | 1.089e+08 |
| trmm | Kimi-K3 | median | 172.9 | 6.55 | 2.586e+09 | 4.63 | 7.221e+05 | 1.224e+08 | 3.783e+06 |
| 2mm | Kimi-K3.1-Pro | best | 152.6 | 6.99 | 9.235e+08 | 1.87 | 9.294e+04 | 2.173e+08 | 1.254e+08 |
| 2mm | Kimi-K3.1-Pro | median | 220.7 | 4.83 | 2.547e+09 | 3.59 | 1.284e+06 | 1.449e+08 | 3.43e+06 |
| 3mm | Kimi-K3.1-Pro | best | 148.8 | 7.55 | 9.626e+08 | 2.00 | 1.12e+05 | 1.826e+08 | 9.566e+07 |
| 3mm | Kimi-K3.1-Pro | median | 193.7 | 5.80 | 2.367e+09 | 3.78 | 1.495e+06 | 1.505e+08 | 3.784e+06 |
| sort8 | Kimi-K3.1-Pro | best | 21.26 | 10.47 | 1.049e+08 | 1.54 | 27 | 2.098e+06 | 6114 |
| sort8 | Kimi-K3.1-Pro | median | 23.06 | 9.66 | 1.992e+08 | 2.69 | 34 | 2.098e+06 | 6776 |
| bicg | Kimi-K3.1-Pro | best | 8.306 | 7.77 | 3.2e+07 | 1.19 | 3819 | 6.042e+06 | 6.04e+04 |
| bicg | Kimi-K3.1-Pro | median | 7.984 | 8.09 | 4.398e+07 | 1.72 | 3816 | 6.067e+06 | 3.978e+04 |
| dot | Kimi-K3.1-Pro | best | 11.65 | 1.43 | 2.202e+07 | 0.60 | 18 | 4.195e+06 | 3.451e+05 |
| dot | Kimi-K3.1-Pro | median | 12.01 | 1.38 | 1.678e+07 | 0.44 | 22 | 4.195e+06 | 4.366e+05 |
| gemm | Kimi-K3.1-Pro | best | 117 | 4.15 | 8.169e+08 | 2.16 | 7.318e+04 | 1.656e+08 | 1.24e+08 |
| gemm | Kimi-K3.1-Pro | median | 174.9 | 2.78 | 2.737e+09 | 4.82 | 9.022e+05 | 1.28e+08 | 3.239e+06 |
| syrk | Kimi-K3.1-Pro | best | 83.98 | 5.99 | 5.962e+08 | 2.19 | 1.843e+05 | 1.092e+08 | 1.317e+07 |
| syrk | Kimi-K3.1-Pro | median | 163.4 | 3.08 | 1.458e+09 | 2.77 | 7.22e+05 | 9.245e+07 | 2.374e+06 |
| trmm | Kimi-K3.1-Pro | best | 138.4 | 8.18 | 7.649e+08 | 1.71 | 9.282e+04 | 2.083e+08 | 1.088e+08 |
| trmm | Kimi-K3.1-Pro | median | 186.5 | 6.07 | 2.116e+09 | 3.52 | 7.22e+05 | 1.23e+08 | 3.79e+06 |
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


