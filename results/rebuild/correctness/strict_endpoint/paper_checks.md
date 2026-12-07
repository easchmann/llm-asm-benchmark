# Rebuilt results against the numbers in the paper text

| statement | paper | rebuilt | difference |
|---|---|---|---|
| textbook (21 variants): final passing cells | 8,205 | 8,205 | +0 |
| textbook: strict rejects | 84 | 84 | +0 |
| textbook: fail held-out | 67 | 67 | +0 |
| textbook: fail poisoned registers | 16 | 16 | +0 |
| textbook: fail at the benchmark sizes | 18 | 18 | +0 |
| textbook: cells with a timing row at both sizes (timed) | 8,201 | 8,201 | +0 |
| textbook: wrong at the benchmark sizes (all cells) | 11 | 11 | +0 |
| textbook: crash at the benchmark sizes (all cells) | 7 | 7 | +0 |
| textbook: wrong among timed | 11 | 11 | +0 |
| textbook: crash among timed | 7 | 7 | +0 |
| textbook: exceed the 120 s timing limit but correct (ok_slow, timed cells) | 22 | 18 | -4 |
| textbook: cells never timed on main | 4 | 4 | +0 |
| textbook, all timed cells of the four timed runs (not only the 21 variants): exceed 120 s but correct | 22 | 22 | +0 |
| main runs (16 variants): final passing cells | 6,643 | 6,644 | +1 |
| main runs: fail held-out | 33 | 33 | +0 |
| main runs: of these fail at the held-out sizes or seeds | 17 | 17 | +0 |
| main runs: of these fail only misaligned | 16 | 16 | +0 |
| main runs: fail only the NaN guard run | 13 | 13 | +0 |
| all runs: final passing cells | 20,375 | 20,393 | +18 |
| all runs: fail held-out | 107 | 108 | +1 |
| textbook (all six runs): final passing cells | 17,413 | 17,425 | +12 |
| textbook (all six runs): fail held-out | 103 | 104 | +1 |
| application: final passing cells | 1,993 | 1,998 | +5 |
| application: fail held-out | 4 | 4 | +0 |
| library: final passing cells | 969 | 970 | +1 |
| library: fail held-out | 0 | 0 | +0 |
| all runs: fail only the NaN guard run | 27 | 27 | +0 |
| all runs: held-out failures on the BLAS-1 kernels | 56 | 56 | +0 |
| BLAS-1 held-out failures that fail only misaligned | 37 | 37 | +0 |
| poisoned registers: failing, textbook-21 variants | 16 | 16 | +0 |
| application: final passing cells (strict denominators) | 1,998 | 1,998 | +0 |
| application: strict rejects | 100 | 100 | +0 |
| application: crash at the large size | 96 | 96 | +0 |
| application: fail held-out | 4 | 4 | +0 |
| application: timed (timing rows at both sizes) | 1,993 | 1,993 | +0 |
| Kimi-K3, application: cells answered of 180 | 124 | 124 | +0 |
| Kimi-K3, application: cells without an answer | 56 | 56 | +0 |
| Kimi-K3, application: no answer on faceflux (spark + ni) | 38 | 38 | +0 |
| Kimi-K3, application: no answer on weno | 12 | 12 | +0 |
| Kimi-K3, application: no answer on riemann | 6 | 6 | +0 |
| library: final passing cells | 970 | 970 | +0 |
| library: crash at the benchmark sizes | 4 | 4 | +0 |
| library: wrong at the benchmark sizes | 1 | 1 | +0 |
| library: strict rejects | 5 | 5 | +0 |
| library: cg cells answered of 320 | 305 | 305 | +0 |
| Kimi-K3, library: cells answered of 80 | 65 | 65 | +0 |
| Qwen3.8-27B (reasoning), textbook: cells without an answer | 9 | 9 | +0 |
| faulty variants: total | 131 | 131 | +0 |
| faulty variants: missed by the visible tests | 11 | 11 | +0 |

Different rows: 8 of 49.
