# Transformed-C controls

3 sessions: 20261204T115709 (kernel 6.12.0-264.21.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5)), 20261204T120537 (kernel 6.12.0-264.21.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5)), 20261204T121359 (kernel 6.12.0-264.21.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5))

## Times (median over all timings of the sessions), ms

| kernel | size | gcc -O2 | gcc -O3 | -O3 fast-math | clang -O3 | transformed C builds | control (build) | spread of gcc -O2 between sessions |
|---|---|---|---|---|---|---|---|---|
| 2mm | small | 0.4658 | 0.4666 | 0.4674 | 0.735 | xform-clang-O3 0.07811, xform-gcc-O3 0.06247, xform-gcc-O3-fm 0.06247, xform_uj-clang-O3 0.05415, xform_uj-gcc-O3 0.05441, xform_uj-gcc-O3-fm 0.05441 | 0.05415 (xform_uj-clang-O3-native) | 0.4% over 3 |
| 2mm | large | 1066 | 1067 | 1071 | 1718 | xform-clang-O3 170.9, xform-gcc-O3 135.3, xform-gcc-O3-fm 135.3, xform_uj-clang-O3 142.1, xform_uj-gcc-O3 142.3, xform_uj-gcc-O3-fm 142.3 | 135.3 (xform-gcc-O3-native) | 0.2% over 3 |
| 3mm | small | 0.7039 | 0.7052 | 0.7052 | 1.131 | xform-clang-O3 0.1209, xform-gcc-O3 0.1059, xform-gcc-O3-fm 0.1059, xform_uj-clang-O3 0.08397, xform_uj-gcc-O3 0.08422, xform_uj-gcc-O3-fm 0.08422 | 0.08397 (xform_uj-clang-O3-native) | 0.5% over 3 |
| 3mm | large | 1124 | 1124 | 1124 | 1787 | xform-clang-O3 170.9, xform-gcc-O3 145.1, xform-gcc-O3-fm 145.1, xform_uj-clang-O3 124.3, xform_uj-gcc-O3 124.1, xform_uj-gcc-O3-fm 124.1 | 124.1 (xform_uj-gcc-O3-native) | 0.2% over 3 |
| trmm | small | 0.3857 | 0.3867 | 0.3867 | 0.5713 | xform-clang-O3 0.06501, xform-gcc-O3 0.05833, xform-gcc-O3-fm 0.05833, xform_uj-clang-O3 0.04525, xform_uj-gcc-O3 0.04469, xform_uj-gcc-O3-fm 0.04469 | 0.04469 (xform_uj-gcc-O3-native) | 0.0% over 3 |
| trmm | large | 1130 | 1132 | 1132 | 1426 | xform-clang-O3 140.1, xform-gcc-O3 147, xform-gcc-O3-fm 147, xform_uj-clang-O3 118.8, xform_uj-gcc-O3 118.8, xform_uj-gcc-O3-fm 118.8 | 118.8 (xform_uj-clang-O3-native) | 0.2% over 3 |
| gemm | small | 0.4781 | 0.1021 | 0.1021 | 0.1086 | xform-clang-O3 0.1086, xform-gcc-O3 0.07921, xform-gcc-O3-fm 0.07921, xform_uj-clang-O3 0.07942, xform_uj-gcc-O3 0.07249, xform_uj-gcc-O3-fm 0.07249 | 0.07249 (xform_uj-gcc-O3-native) | 0.6% over 3 |
| gemm | large | 489.8 | 149.1 | 149.1 | 138.2 | xform-clang-O3 138.4, xform-gcc-O3 118.7, xform-gcc-O3-fm 118.7, xform_uj-clang-O3 123.3, xform_uj-gcc-O3 124.8, xform_uj-gcc-O3-fm 124.8 | 118.7 (xform-gcc-O3-native) | 0.1% over 3 |
| syrk | small | 0.1896 | 0.1071 | 0.1071 | 0.2511 | xform-clang-O3 0.09807, xform-gcc-O3 0.04641, xform-gcc-O3-fm 0.04349 | 0.04349 (xform-gcc-O3-native-fastmath) | 0.2% over 3 |
| syrk | large | 505.2 | 464.5 | 464.5 | 536 | xform-clang-O3 180.4, xform-gcc-O3 133.1, xform-gcc-O3-fm 130.2 | 130.2 (xform-gcc-O3-native-fastmath) | 0.2% over 3 |
| bicg | small | 0.05196 | 0.05197 | 0.05197 | 0.05161 | xform-clang-O3 0.004934, xform-gcc-O3 0.002595, xform-gcc-O3-fm 0.002521 | 0.002521 (xform-gcc-O3-native-fastmath) | 0.0% over 3 |
| bicg | large | 64.65 | 64.72 | 64.72 | 64.73 | xform-clang-O3 10.92, xform-gcc-O3 7.879, xform-gcc-O3-fm 7.868 | 7.868 (xform-gcc-O3-native-fastmath) | 0.1% over 3 |
| mvt | small | 0.02358 | 0.0236 | 0.0236 | 0.03779 | xform-clang-O3 0.004774, xform-gcc-O3 0.002388, xform-gcc-O3-fm 0.002374 | 0.002374 (xform-gcc-O3-native-fastmath) | 0.0% over 3 |
| mvt | large | 43.82 | 43.8 | 43.8 | 60.83 | xform-clang-O3 10.93, xform-gcc-O3 8.082, xform-gcc-O3-fm 7.96 | 7.96 (xform-gcc-O3-native-fastmath) | 0.4% over 3 |
| atax | small | 0.02085 | 0.01487 | 0.01487 | 0.02258 | xform-clang-O3 0.004905, xform-gcc-O3 0.004944, xform-gcc-O3-fm 0.004536 | 0.004536 (xform-gcc-O3-native-fastmath) | 0.4% over 3 |
| atax | large | 23.8 | 18.77 | 18.77 | 30.56 | xform-clang-O3 12.77, xform-gcc-O3 9.759, xform-gcc-O3-fm 9.707 | 9.707 (xform-gcc-O3-native-fastmath) | 1.0% over 3 |
| gemver | small | 0.03781 | 0.02656 | 0.02696 | 0.04071 | xform-clang-O3 0.006969, xform-gcc-O3 0.004762, xform-gcc-O3-fm 0.004437 | 0.004437 (xform-gcc-O3-native-fastmath) | 0.1% over 3 |
| gemver | large | 61.72 | 53.95 | 54.15 | 69.55 | xform-clang-O3 19.46, xform-gcc-O3 13.82, xform-gcc-O3-fm 13.75 | 13.75 (xform-gcc-O3-native-fastmath) | 0.4% over 3 |
| gesummv | small | 0.02993 | 0.02984 | 0.02984 | 0.02998 | xform-clang-O3 0.00331, xform-gcc-O3 0.01226, xform-gcc-O3-fm 0.01127 | 0.00331 (xform-clang-O3-native) | 0.0% over 3 |
| gesummv | large | 36.46 | 36.63 | 36.63 | 36.62 | xform-clang-O3 6.713, xform-gcc-O3 17.03, xform-gcc-O3-fm 14.09 | 6.713 (xform-clang-O3-native) | 0.6% over 3 |
| sort8 | small | 0.1023 | 0.1023 | 0.1023 | 0.01902 | xform-clang-O3 0.01083, xform-gcc-O3 0.009511, xform-gcc-O3-fm 0.009511 | 0.009511 (xform-gcc-O3-native) | 0.2% over 3 |
| sort8 | large | 222.7 | 222.7 | 222.7 | 115.1 | xform-clang-O3 23.19, xform-gcc-O3 20.71, xform-gcc-O3-fm 20.71 | 20.71 (xform-gcc-O3-native) | 0.1% over 3 |
| dot | small | 0.007444 | 0.007427 | 0.001864 | 0.0124 | xform-clang-O3 0.00126, xform-gcc-O3 0.001256, xform-gcc-O3-fm 0.001256 | 0.001256 (xform-gcc-O3-native-fastmath) | 0.1% over 3 |
| dot | large | 16.79 | 16.66 | 11.25 | 27.81 | xform-clang-O3 10.46, xform-gcc-O3 12.18, xform-gcc-O3-fm 12.19 | 10.46 (xform-clang-O3-native) | 0.7% over 3 |
| nrm2 | small | 0.0149 | 0.01488 | 0.003733 | 0.02482 | xform-clang-O3 0.001649, xform-gcc-O3 0.001578, xform-gcc-O3-fm 0.001577 | 0.001577 (xform-gcc-O3-native-fastmath) | 0.0% over 3 |
| nrm2 | large | 31.98 | 32.93 | 14.46 | 52.87 | xform-clang-O3 15.09, xform-gcc-O3 14.94, xform-gcc-O3-fm 14.92 | 14.46 (gcc-O3-native-fastmath) | 0.7% over 3 |

## Agreement of the control sessions with the main sessions (gcc -O3 over gcc -O2)

| kernel | size | main | control sessions |
|---|---|---|---|
| 2mm | small | 1.00 | 1.00 |
| 2mm | large | 1.00 | 1.00 |
| 3mm | small | 1.00 | 1.00 |
| 3mm | large | 1.00 | 1.00 |
| trmm | small | 1.04 | 1.00 |
| trmm | large | 1.00 | 1.00 |
| gemm | small | 4.35 | 4.68 |
| gemm | large | 3.27 | 3.28 |
| syrk | small | 1.80 | 1.77 |
| syrk | large | 1.09 | 1.09 |
| bicg | small | 1.00 | 1.00 |
| bicg | large | 1.00 | 1.00 |
| mvt | small | 1.00 | 1.00 |
| mvt | large | 1.00 | 1.00 |
| atax | small | 1.34 | 1.40 |
| atax | large | 1.26 | 1.27 |
| gemver | small | 1.42 | 1.42 |
| gemver | large | 1.14 | 1.14 |
| gesummv | small | 1.00 | 1.00 |
| gesummv | large | 1.00 | 1.00 |
| sort8 | small | 1.00 | 1.00 |
| sort8 | large | 1.00 | 1.00 |
| dot | small | 1.00 | 1.00 |
| dot | large | 0.99 | 1.01 |
| nrm2 | small | 1.00 | 1.00 |
| nrm2 | large | 0.99 | 0.97 |

Ratio control / main: median 1.000, min 0.959, max 1.078 over 26 kernel-size pairs.

## Table of the appendix (small / large)

xC/O3 = control over gcc -O3 on the reference; O3 = geomean speed of a model's passing cells over gcc -O3; xC = the same over the control. Each cell: this run (paper).

| kernel | xC/O3 | Claude Opus 5 O3 | Claude Opus 5 xC | Claude Opus 5.5 O3 | Claude Opus 5.5 xC | Kimi-K3 O3 | Kimi-K3 xC |
|---|---|---|---|---|---|---|---|
| 2mm | 8.6 / 7.9 (8.6 / 7.9) | 7.1 / 7.3 (7.1 / 7.3) | 0.8 / 0.9 (0.8 / 0.9) | 5.1 / 5.8 (5.1 / 5.8) | 0.6 / 0.7 (0.6 / 0.7) | 4.7 / 5.3 (4.7 / 5.3) | 0.5 / 0.7 (0.5 / 0.7) |
| 3mm | 8.4 / 9.1 (8.4 / 9.1) | 10.5 / 10.9 (10.5 / 10.9) | 1.2 / 1.2 (1.2 / 1.2) | 4.7 / 6.0 (4.7 / 6.0) | 0.6 / 0.7 (0.6 / 0.7) | 5.1 / 5.4 (5.1 / 5.4) | 0.6 / 0.6 (0.6 / 0.6) |
| trmm | 8.3 / 9.5 (8.4 / 9.6) | 8.6 / 8.1 (8.6 / 8.1) | 1.0 / 0.9 (1.0 / 0.8) | 4.7 / 6.9 (4.7 / 6.9) | 0.6 / 0.7 (0.6 / 0.7) | 5.1 / 5.2 (5.1 / 5.2) | 0.6 / 0.5 (0.6 / 0.5) |
| gemm | 1.5 / 1.3 (1.5 / 1.3) | 1.5 / 1.3 (1.5 / 1.3) | 1.0 / 1.1 (1.0 / 1.0) | 0.9 / 1.0 (0.9 / 1.0) | 0.6 / 0.8 (0.6 / 0.8) | 0.8 / 1.0 (0.8 / 1.0) | 0.5 / 0.8 (0.5 / 0.8) |
| syrk | 2.4 / 3.6 (2.4 / 3.5) | 2.9 / 5.4 (2.9 / 5.4) | 1.2 / 1.5 (1.2 / 1.5) | 1.2 / 2.1 (1.2 / 2.1) | 0.5 / 0.6 (0.5 / 0.6) | 1.5 / 2.9 (1.5 / 2.9) | 0.6 / 0.8 (0.6 / 0.8) |
| bicg | 20.6 / 8.2 (20.6 / 8.3) | 20.9 / 8.1 (20.9 / 8.1) | 1.0 / 1.0 (1.0 / 1.0) | 17.1 / 7.9 (17.1 / 7.9) | 0.8 / 1.0 (0.8 / 1.0) | 16.3 / 7.6 (16.3 / 7.6) | 0.8 / 0.9 (0.8 / 0.9) |
| mvt | 9.9 / 5.5 (9.9 / 5.6) | 9.5 / 4.5 (9.5 / 4.5) | 1.0 / 0.8 (1.0 / 0.8) | 7.5 / 4.7 (7.5 / 4.7) | 0.8 / 0.9 (0.8 / 0.9) | 6.8 / 4.0 (6.8 / 4.0) | 0.7 / 0.7 (0.7 / 0.7) |
| atax | 3.4 / 1.9 (3.4 / 2.0) | 4.3 / 2.0 (4.3 / 2.0) | 1.3 / 1.0 (1.3 / 1.0) | 3.1 / 1.9 (3.1 / 1.9) | 0.9 / 1.0 (0.9 / 1.0) | 3.1 / 1.6 (3.1 / 1.6) | 0.9 / 0.8 (0.9 / 0.8) |
| gemver | 6.0 / 3.9 (6.0 / 4.0) | 4.2 / 2.7 (4.2 / 2.7) | 0.7 / 0.7 (0.7 / 0.7) | 3.4 / 2.3 (3.4 / 2.3) | 0.6 / 0.6 (0.6 / 0.6) | 3.0 / 2.3 (3.0 / 2.3) | 0.5 / 0.6 (0.5 / 0.6) |
| gesummv | 9.0 / 5.4 (9.0 / 5.5) | 18.1 / 5.9 (18.1 / 5.9) | 2.0 / 1.1 (2.0 / 1.1) | 18.1 / 5.8 (18.1 / 5.8) | 2.0 / 1.1 (2.0 / 1.1) | 14.0 / 6.0 (14.0 / 6.0) | 1.5 / 1.1 (1.5 / 1.1) |
| sort8 | 10.8 / 10.8 (10.8 / 10.8) | 18.1 / 17.0 (18.1 / 17.0) | 1.7 / 1.6 (1.7 / 1.6) | 9.5 / 9.7 (9.5 / 9.7) | 0.9 / 0.9 (0.9 / 0.9) | 9.5 / 9.7 (9.5 / 9.7) | 0.9 / 0.9 (0.9 / 0.9) |
| dot | 5.9 / 1.6 (5.9 / 1.6) | 5.9 / 1.4 (5.9 / 1.4) | 1.0 / 0.9 (1.0 / 0.8) | 5.4 / 1.4 (5.4 / 1.4) | 0.9 / 0.8 (0.9 / 0.8) | 3.8 / 1.3 (3.8 / 1.3) | 0.6 / 0.8 (0.6 / 0.8) |
| nrm2 | 9.4 / 2.2 (9.4 / 2.2) | 8.1 / 2.1 (8.1 / 2.1) | 0.9 / 0.9 (0.9 / 0.9) | 11.6 / 2.3 (11.6 / 2.3) | 1.2 / 1.0 (1.2 / 1.0) | 5.9 / 2.1 (5.9 / 2.1) | 0.6 / 0.9 (0.6 / 0.9) |

Cells differing from the paper by more than rounding (0.05 plus 1%): 0 of 182.

| column | kernel | size | this run | paper |
|---|---|---|---|---|

The model O3 columns do not use the control sessions (main timings only): 0 of 78 cells differ from the paper.

## Fastest passing assembly against the control (speed over gcc -O2, main timings; control from the control sessions)

| kernel | size | fastest asm | model | control | asm / control | asm / gcc -O3 (main) |
|---|---|---|---|---|---|---|
| 2mm | small | 12.11 | claude-opus-5@thinking-on (desc_claude) | 8.60 (xform_uj-clang-O3-native) | 1.41 | 12.15 |
| 2mm | large | 13.24 | claude-opus-5@thinking-on (desc_claude) | 7.88 (xform-gcc-O3-native) | 1.68 | 13.27 |
| 3mm | small | 14.89 | claude-opus-5@thinking-on (desc_claude) | 8.38 (xform_uj-clang-O3-native) | 1.78 | 14.95 |
| 3mm | large | 16.67 | claude-opus-5@thinking-on (desc_claude) | 9.06 (xform_uj-gcc-O3-native) | 1.84 | 16.68 |
| trmm | small | 12.79 | GLM-5.3-Flash@reasoning-none (desc_thinking) | 8.63 (xform_uj-gcc-O3-native) | 1.48 | 12.30 |
| trmm | large | 16.43 | claude-opus-5@thinking-on (desc_claude) | 9.51 (xform_uj-clang-O3-native) | 1.73 | 16.41 |
| gemm | small | 9.87 | claude-opus-5@thinking-on (desc_claude) | 6.60 (xform_uj-gcc-O3-native) | 1.50 | 2.27 |
| gemm | large | 9.24 | claude-opus-5@thinking-on (desc_claude) | 4.12 (xform-gcc-O3-native) | 2.24 | 2.82 |
| syrk | small | 7.13 | claude-opus-5@thinking-on (desc_claude) | 4.36 (xform-gcc-O3-native-fastmath) | 1.63 | 3.96 |
| syrk | large | 10.84 | claude-opus-5@thinking-on (desc_claude) | 3.88 (xform-gcc-O3-native-fastmath) | 2.79 | 9.97 |
| bicg | small | 25.32 | claude-opus-5@thinking-on (desc_claude) | 20.61 (xform-gcc-O3-native-fastmath) | 1.23 | 25.32 |
| bicg | large | 12.64 | claude-opus-5@thinking-on (desc_claude) | 8.22 (xform-gcc-O3-native-fastmath) | 1.54 | 12.68 |
| mvt | small | 10.43 | claude-opus-5@thinking-on (desc_claude) | 9.94 (xform-gcc-O3-native-fastmath) | 1.05 | 10.44 |
| mvt | large | 5.66 | claude-opus-5@thinking-off (desc_claude) | 5.50 (xform-gcc-O3-native-fastmath) | 1.03 | 5.67 |
| atax | small | 8.86 | claude-opus-5@thinking-on (desc_claude) | 4.60 (xform-gcc-O3-native-fastmath) | 1.93 | 6.61 |
| atax | large | 3.29 | claude-opus-5@thinking-on (desc_claude) | 2.45 (xform-gcc-O3-native-fastmath) | 1.34 | 2.61 |
| gemver | small | 7.41 | claude-opus-5@thinking-on (desc_claude) | 8.52 (xform-gcc-O3-native-fastmath) | 0.87 | 5.21 |
| gemver | large | 3.81 | claude-opus-5@thinking-on (desc_claude) | 4.49 (xform-gcc-O3-native-fastmath) | 0.85 | 3.34 |
| gesummv | small | 19.86 | claude-opus-5@thinking-on (desc_claude) | 9.04 (xform-clang-O3-native) | 2.20 | 19.79 |
| gesummv | large | 6.40 | MiMo-V2.6-Pro-RL (desc_full) | 5.43 (xform-clang-O3-native) | 1.18 | 6.40 |
| sort8 | small | 21.76 | GLM-5.3-Flash@reasoning-none (desc_thinking) | 10.76 (xform-gcc-O3-native) | 2.02 | 21.76 |
| sort8 | large | 19.12 | claude-opus-5@thinking-off (desc_claude) | 10.75 (xform-gcc-O3-native) | 1.78 | 19.12 |
| dot | small | 5.95 | MiMo-V2.6-Pro-RL (desc_full) | 5.93 (xform-gcc-O3-native-fastmath) | 1.00 | 5.93 |
| dot | large | 1.60 | MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | 1.61 (xform-clang-O3-native) | 1.00 | 1.62 |
| nrm2 | small | 11.90 | claude-opus-5@thinking-off (desc_claude) | 9.44 (xform-gcc-O3-native-fastmath) | 1.26 | 11.88 |
| nrm2 | large | 2.45 | Kimi-K3 (desc_full) | 2.21 (gcc-O3-native-fastmath) | 1.11 | 2.49 |
