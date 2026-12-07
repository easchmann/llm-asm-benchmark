# Share of passing programs that are vectorised, per kernel

Programs = final programs of the 21 variants that are strict-correct (strict_ok); share = dynamic packed share >= 0.5. Five strongest = first five rows of tab:pass: Claude Opus 5, Claude Opus 5.5, Kimi-K3.1-Pro, Claude Sonnet 5.5, Claude Haiku 5.5. static = packed arithmetic anywhere in the object file.

| kernel | programs (all) | vectorised % (all) | static % (all) | programs (five) | vectorised % (five) | static % (five) | median share (all) |
|---|---|---|---|---|---|---|---|
| 2mm | 311 | 62 | 63 | 100 | 66 | 66 | 0.99 |
| 3mm | 313 | 62 | 62 | 100 | 74 | 74 | 1.00 |
| atax | 334 | 71 | 78 | 100 | 85 | 95 | 1.00 |
| axpy | 359 | 98 | 98 | 100 | 99 | 99 | 1.00 |
| bicg | 340 | 76 | 80 | 100 | 84 | 91 | 1.00 |
| dot | 336 | 87 | 88 | 100 | 84 | 84 | 1.00 |
| gemm | 335 | 85 | 85 | 100 | 94 | 94 | 1.00 |
| gemver | 311 | 63 | 74 | 100 | 67 | 75 | 1.00 |
| gesummv | 312 | 72 | 72 | 100 | 81 | 81 | 1.00 |
| heat3d | 312 | 69 | 69 | 100 | 89 | 89 | 1.00 |
| histogram | 385 | 0 | 4 | 100 | 0 | 12 | 0.00 |
| jacobi1d | 356 | 81 | 81 | 100 | 96 | 96 | 1.00 |
| jacobi2d | 333 | 78 | 78 | 99 | 97 | 97 | 1.00 |
| lower_bound | 341 | 4 | 4 | 100 | 4 | 4 | 0.00 |
| mvt | 358 | 72 | 82 | 100 | 87 | 98 | 1.00 |
| nrm2 | 347 | 86 | 87 | 100 | 82 | 82 | 1.00 |
| popcount | 352 | 55 | 56 | 98 | 72 | 72 | 0.62 |
| prefix_sum | 362 | 32 | 39 | 100 | 33 | 35 | 0.00 |
| scal | 363 | 97 | 97 | 100 | 99 | 99 | 1.00 |
| sort8 | 328 | 23 | 23 | 100 | 20 | 20 | 0.00 |
| spmv | 355 | 3 | 21 | 100 | 1 | 25 | 0.00 |
| syrk | 320 | 72 | 75 | 100 | 71 | 73 | 0.99 |
| trmm | 311 | 87 | 87 | 98 | 96 | 96 | 1.00 |
| trmv | 347 | 78 | 78 | 100 | 96 | 96 | 1.00 |
