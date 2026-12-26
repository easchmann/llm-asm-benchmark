# Repeat session 20261204T113947

supercomp01a.r-ccs27.riken.jp core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5), clang version 21.1.8 (RESF 21.1.8-1.el10), microcode 0x830107c, boost 1, governor performance

Sample: seed 0, population {'textbook': 9553, 'application': 1895, 'library': 922}.

## Same binary, timed twice in one session

200 programs, 400 (program, size) pairs with both timings ok (0 pairs without; 0 pairs include a timing flagged contended after 5 tries).

Relative difference |t2 / t1 - 1| of the median time of the two processes (t1 = first pass, t2 = second pass).

- all pairs: median 0.23%, 90th 1.37%, max 23.82%; within 1%: 344 of 400 (86.0%); within 2%: 94.5%; within 5%: 98.0%
- per program, the larger of its two sizes: median 0.48%, 90th 2.17%, max 23.82%; within 1%: 74.5% of 200 programs
- by pass: mean t2/t1 - 1 = +0.06% (a trend between the passes would show here)

| group | pairs | median | within 1% | within 5% | max |
|---|---|---|---|---|---|
| set application | 62 | 0.22% | 90.3% | 96.8% | 21.8% |
| set library | 30 | 0.30% | 86.7% | 93.3% | 23.8% |
| set textbook | 308 | 0.23% | 85.1% | 98.7% | 15.7% |
| size large | 200 | 0.33% | 86.5% | 99.0% | 21.8% |
| size small | 200 | 0.13% | 85.5% | 97.0% | 23.8% |

Largest differences:

| kernel | size | set | t1 ms | t2 ms | diff |
|---|---|---|---|---|---|
| cholesky | small | library | 0.1142 | 0.1415 | 23.8% |
| spark_rkupdate | large | application | 11.76 | 14.32 | 21.8% |
| spmv | small | textbook | 0.00996 | 0.008398 | 15.7% |
| axpy | small | textbook | 0.001817 | 0.00155 | 14.7% |
| fft | large | library | 129.7 | 144.4 | 11.3% |
| spmv | small | textbook | 0.007485 | 0.008093 | 8.1% |
| bicg | small | textbook | 0.0189 | 0.01775 | 6.1% |
| spark_shockdetect | small | application | 0.05309 | 0.0503 | 5.3% |
| jacobi2d | small | textbook | 0.3242 | 0.3389 | 4.5% |
| sort8 | small | textbook | 0.01829 | 0.0191 | 4.4% |

gcc -O2 reference at the end vs at the start of the session: 74 kernel-size pairs, median 0.34%, 90th 1.09%, max 4.09%; 19 canary measurements.

## Main timings timed again in this session

gcc -O2 reference object identical to the main runs' in 37 of 37 kernels.

50 programs, 100 (program, size) pairs re-timed.

raw = time now / time in the main run; ref = gcc -O2 now / gcc -O2 in the main run's session; normalised = raw / ref (speed over gcc -O2 now vs then, the quantity the speed results combine).

| group | pairs | median raw | median abs. dev. raw | median ref | median abs. dev. normalised | max abs. dev. normalised | normalised outside 5% |
|---|---|---|---|---|---|---|---|
| all | 100 | 1.000 | 0.38% | 0.999 | 0.50% | 256.3% | 6 |
| size small | 50 | 1.000 | 0.21% | 1.000 | 0.30% | 256.3% | 5 |
| size large | 50 | 0.999 | 0.46% | 0.998 | 0.82% | 5.4% | 1 |
| set application | 16 | 0.996 | 0.50% | 0.996 | 0.46% | 3.3% | 0 |
| set library | 8 | 1.001 | 0.37% | 1.005 | 0.75% | 2.4% | 0 |
| set textbook | 76 | 1.000 | 0.37% | 1.000 | 0.46% | 256.3% | 6 |
| main session 20261029T171721 (kernel 6.12.0-211.68.1.el10_2.x86_64) | 28 | 1.000 | 0.38% | 0.999 | 0.30% | 6.6% | 1 |
| main session 20261104T104324 (kernel 6.12.0-211.69.1.el10_2.x86_64) | 34 | 1.000 | 0.35% | 1.000 | 0.59% | 256.3% | 3 |
| main session 20261109T103604 (kernel 6.12.0-211.74.1.el10_2.x86_64) | 12 | 0.995 | 0.64% | 0.995 | 0.39% | 3.3% | 0 |
| main session 20261111T161117 (kernel 6.12.0-211.74.1.el10_2.x86_64) | 6 | 1.002 | 0.38% | 1.007 | 1.17% | 2.4% | 0 |
| main session 20261118T163000 (kernel 6.12.0-211.74.1.el10_2.x86_64) | 14 | 1.000 | 0.43% | 1.000 | 0.64% | 31.1% | 2 |
| main session 20261119T105358 (kernel 6.12.0-264.16.1.el10_3.x86_64) | 4 | 0.999 | 0.31% | 0.997 | 0.72% | 2.3% | 0 |
| main session 20261119T112511 (kernel 6.12.0-264.16.1.el10_3.x86_64) | 2 | 0.998 | 0.32% | 1.001 | 0.31% | 0.5% | 0 |

Largest normalised deviations:

| kernel | size | set | main session | normalised | raw | ref |
|---|---|---|---|---|---|---|
| histogram | small | textbook | 20261104T104324 | 3.563 | 3.562 | 1.000 |
| spmv | small | textbook | 20261118T163000 | 0.689 | 0.916 | 1.328 |
| spmv | small | textbook | 20261104T104324 | 0.761 | 0.972 | 1.278 |
| gemm | small | textbook | 20261104T104324 | 0.928 | 0.998 | 1.075 |
| gemm | small | textbook | 20261029T171721 | 0.934 | 1.002 | 1.072 |
| gesummv | large | textbook | 20261118T163000 | 0.946 | 0.945 | 0.999 |
| popcount | large | textbook | 20261029T171721 | 1.039 | 1.039 | 1.000 |
| gesummv | large | textbook | 20261104T104324 | 0.961 | 0.958 | 0.996 |
| gesummv | large | textbook | 20261104T104324 | 1.037 | 1.033 | 0.996 |
| gesummv | large | textbook | 20261029T171721 | 1.034 | 1.032 | 0.998 |

gcc -O2 reference, now over main run (same session as the program), geomean per kernel and size, largest moves:

| kernel | size | ref now / then (median over programs) |
|---|---|---|
| spmv | small | 1.303 |
| trmm | small | 0.921 |
| gemm | small | 1.074 |
| gemm | large | 1.019 |
| histogram | large | 1.017 |
| jacobi2d | large | 1.016 |
| cg | large | 1.016 |
| syrk | small | 0.986 |
| spark_shockdetect | small | 1.013 |
| ni_faceflux | small | 0.989 |
