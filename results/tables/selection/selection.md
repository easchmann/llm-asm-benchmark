| rule | top 13 | in the 13 controls | not in the controls | next 3 |
|---|---|---|---|---|
| Opus 5, Opus 5.5, Kimi-K3, small, geomean | bicg gesummv sort8 nrm2 mvt 3mm trmm 2mm trmv dot gemver atax lower_bound | 11 | lower_bound trmv | popcount syrk heat3d |
| Opus 5, Opus 5.5, Kimi-K3, large, geomean | sort8 bicg 3mm trmm 2mm gesummv mvt syrk gemver trmv nrm2 atax lower_bound | 11 | lower_bound trmv | dot popcount histogram |
| Opus 5, Opus 5.5, Kimi-K3, both, geomean | bicg sort8 gesummv 3mm trmm mvt 2mm nrm2 trmv gemver dot atax syrk | 12 | trmv | lower_bound popcount histogram |
| MiMo, Kimi-K3.1-Pro, small, geomean | bicg gesummv sort8 mvt trmm 3mm dot 2mm trmv nrm2 atax gemver lower_bound | 11 | lower_bound trmv | syrk popcount heat3d |
| MiMo, Kimi-K3.1-Pro, large, geomean | sort8 bicg trmm 3mm gesummv 2mm mvt syrk trmv gemver nrm2 atax dot | 12 | trmv | histogram lower_bound prefix_sum |
| MiMo, Kimi-K3.1-Pro, both, geomean | bicg gesummv sort8 trmm 3mm mvt 2mm trmv nrm2 dot syrk gemver atax | 12 | trmv | lower_bound popcount heat3d |
| all five, small, geomean | bicg gesummv sort8 mvt nrm2 3mm trmm 2mm dot trmv atax gemver lower_bound | 11 | lower_bound trmv | popcount syrk heat3d |
| all five, large, geomean | sort8 bicg 3mm trmm gesummv 2mm mvt syrk gemver trmv nrm2 atax dot | 12 | trmv | lower_bound histogram gemm |
| all five, both, geomean | bicg sort8 gesummv 3mm trmm mvt 2mm nrm2 trmv gemver dot syrk atax | 12 | trmv | lower_bound popcount histogram |
| Claude Opus 5, small, geomean | bicg gesummv sort8 3mm mvt trmm nrm2 2mm dot trmv lower_bound atax gemver | 11 | lower_bound trmv | popcount syrk gemm |
| Claude Opus 5, large, geomean | sort8 3mm bicg trmm 2mm gesummv syrk mvt gemver lower_bound trmv nrm2 atax | 11 | lower_bound trmv | dot gemm popcount |
| Claude Opus 5, both, geomean | sort8 bicg 3mm gesummv trmm 2mm mvt nrm2 syrk lower_bound trmv gemver atax | 11 | lower_bound trmv | dot popcount gemm |
| Claude Opus 5.5, small, geomean | gesummv bicg nrm2 sort8 mvt trmv dot 2mm 3mm trmm gemver atax lower_bound | 11 | lower_bound trmv | popcount histogram heat3d |
| Claude Opus 5.5, large, geomean | sort8 bicg trmm 3mm gesummv 2mm mvt gemver nrm2 trmv syrk atax dot | 12 | trmv | popcount lower_bound histogram |
| Claude Opus 5.5, both, geomean | bicg gesummv sort8 mvt trmm 2mm 3mm nrm2 trmv gemver dot atax lower_bound | 11 | lower_bound trmv | popcount syrk histogram |
| Kimi-K3, small, geomean | bicg gesummv sort8 mvt nrm2 trmm 3mm 2mm trmv dot atax gemver popcount | 11 | popcount trmv | syrk lower_bound heat3d |
| Kimi-K3, large, geomean | sort8 bicg gesummv 3mm 2mm trmm mvt syrk gemver nrm2 trmv atax dot | 12 | trmv | lower_bound histogram jacobi1d |
| Kimi-K3, both, geomean | bicg sort8 gesummv 3mm mvt trmm 2mm nrm2 trmv gemver atax dot syrk | 12 | trmv | popcount lower_bound heat3d |
| MiMo-V2.6-Pro-RL, small, geomean | gesummv bicg sort8 trmm mvt 3mm dot trmv 2mm nrm2 atax gemver lower_bound | 11 | lower_bound trmv | popcount syrk histogram |
| MiMo-V2.6-Pro-RL, large, geomean | sort8 bicg trmm 3mm gesummv 2mm syrk mvt trmv gemver atax nrm2 dot | 12 | trmv | lower_bound gemm histogram |
| MiMo-V2.6-Pro-RL, both, geomean | bicg gesummv sort8 trmm 3mm 2mm mvt trmv syrk dot gemver nrm2 atax | 12 | trmv | lower_bound popcount histogram |
| Kimi-K3.1-Pro, small, geomean | bicg gesummv sort8 mvt nrm2 2mm 3mm trmm dot trmv atax gemver syrk | 12 | trmv | heat3d lower_bound popcount |
| Kimi-K3.1-Pro, large, geomean | sort8 bicg gesummv trmm 3mm 2mm mvt syrk trmv nrm2 gemver atax dot | 12 | trmv | histogram axpy prefix_sum |
| Kimi-K3.1-Pro, both, geomean | bicg gesummv sort8 mvt 3mm trmm 2mm nrm2 trmv dot gemver syrk atax | 12 | trmv | heat3d lower_bound jacobi2d |

(max over models instead of geomean)

| rule | top 13 | in the 13 controls | not in the controls |
|---|---|---|---|
| Opus 5, Opus 5.5, Kimi-K3, small, max | bicg gesummv sort8 nrm2 3mm mvt trmm 2mm dot trmv lower_bound atax gemver | 11 | lower_bound trmv |
| Opus 5, Opus 5.5, Kimi-K3, large, max | sort8 3mm bicg trmm 2mm gesummv syrk mvt gemver lower_bound nrm2 trmv atax | 11 | lower_bound trmv |
| Opus 5, Opus 5.5, Kimi-K3, both, max | bicg gesummv sort8 nrm2 3mm mvt trmm 2mm dot trmv lower_bound syrk atax | 11 | lower_bound trmv |
| all five, small, max | bicg gesummv sort8 nrm2 3mm mvt trmm 2mm dot trmv lower_bound atax gemver | 11 | lower_bound trmv |
| all five, large, max | sort8 3mm bicg trmm 2mm gesummv syrk mvt gemver lower_bound nrm2 trmv atax | 11 | lower_bound trmv |
| all five, both, max | bicg gesummv sort8 nrm2 3mm mvt trmm 2mm dot trmv lower_bound syrk atax | 11 | lower_bound trmv |

## speed (over gcc -O3, geomean of cells) of the kernels per model, sorted by the mean of all five (small / large)

| kernel | in controls | Claude Opus 5 | Claude Opus 5.5 | Kimi-K3 | MiMo-V2.6-Pro-RL | Kimi-K3.1-Pro |
|---|---|---|---|---|---|---|
| bicg | yes | 20.93 / 8.15 | 17.11 / 7.89 | 16.28 / 7.56 | 15.42 / 7.01 | 17.67 / 8.06 |
| sort8 | yes | 18.09 / 16.98 | 9.54 / 9.71 | 9.53 / 9.66 | 8.23 / 8.22 | 8.04 / 8.07 |
| gesummv | yes | 18.11 / 5.85 | 18.08 / 5.81 | 13.97 / 6.01 | 15.75 / 5.95 | 16.68 / 6.03 |
| 3mm | yes | 10.45 / 10.90 | 4.75 / 5.95 | 5.05 / 5.40 | 6.66 / 6.89 | 4.74 / 5.48 |
| trmm | yes | 8.59 / 8.10 | 4.67 / 6.89 | 5.12 / 5.20 | 7.34 / 6.95 | 4.70 / 5.50 |
| mvt | yes | 9.55 / 4.46 | 7.52 / 4.73 | 6.81 / 3.99 | 7.13 / 3.57 | 6.67 / 4.49 |
| 2mm | yes | 7.10 / 7.26 | 5.12 / 5.76 | 4.68 / 5.35 | 5.06 / 5.53 | 4.84 / 4.84 |
| nrm2 | yes | 8.10 / 2.06 | 11.64 / 2.34 | 5.91 / 2.09 | 3.77 / 1.53 | 5.22 / 1.97 |
| trmv |  | 5.92 / 2.27 | 5.66 / 2.31 | 3.89 / 2.01 | 5.06 / 2.14 | 3.99 / 2.07 |
| gemver | yes | 4.21 / 2.68 | 3.40 / 2.34 | 2.95 / 2.31 | 2.88 / 2.05 | 2.29 / 1.87 |
| dot | yes | 5.93 / 1.39 | 5.40 / 1.37 | 3.83 / 1.32 | 5.85 / 1.41 | 4.36 / 1.35 |
| syrk | yes | 2.85 / 5.41 | 1.16 / 2.06 | 1.51 / 2.87 | 1.94 / 4.29 | 1.42 / 2.61 |
| atax | yes | 4.31 / 1.98 | 3.10 / 1.94 | 3.10 / 1.63 | 3.08 / 1.54 | 2.36 / 1.38 |
| lower_bound |  | 5.74 / 2.51 | 2.81 / 1.15 | 1.49 / 1.07 | 2.53 / 1.19 | 1.26 / 0.88 |
| popcount |  | 2.88 / 1.16 | 2.73 / 1.15 | 1.85 / 0.99 | 1.99 / 1.10 | 1.06 / 0.72 |
| histogram |  | 1.18 / 1.13 | 1.22 / 1.09 | 0.99 / 1.06 | 1.14 / 1.11 | 0.80 / 1.06 |
| heat3d |  | 1.23 / 0.99 | 1.21 / 0.98 | 1.21 / 0.96 | 0.96 / 0.95 | 1.26 / 0.99 |
| gemm | yes | 1.45 / 1.34 | 0.92 / 0.98 | 0.82 / 0.96 | 1.12 / 1.11 | 0.79 / 0.88 |
| axpy |  | 0.98 / 1.00 | 0.99 / 1.00 | 0.95 / 1.00 | 1.02 / 1.01 | 0.97 / 1.00 |
| jacobi2d |  | 1.03 / 0.99 | 1.03 / 1.00 | 0.96 / 0.98 | 0.94 / 0.96 | 1.03 / 0.99 |
| prefix_sum |  | 1.06 / 1.02 | 1.09 / 1.02 | 0.80 / 0.98 | 0.96 / 1.02 | 0.90 / 1.00 |
| jacobi1d |  | 0.99 / 1.00 | 1.00 / 1.01 | 0.99 / 1.00 | 0.96 / 1.00 | 0.81 / 0.88 |
| scal |  | 0.99 / 1.01 | 0.99 / 1.01 | 0.95 / 0.99 | 0.85 / 0.99 | 0.79 / 0.96 |
| spmv |  | 0.63 / 0.79 | 0.68 / 0.95 | 0.69 / 0.97 | 0.74 / 0.93 | 0.71 / 0.99 |
