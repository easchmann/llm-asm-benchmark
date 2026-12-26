# Faulty variants: detection by the visible and the held-out tests

| kernel set | variants | detected by visible tests | missed by visible tests | missed ones caught by held-out tests | detected by visible or held-out | missed by both | missed by both, caught by NaN guard |
|---|---|---|---|---|---|---|---|
| textbook | 46 | 39 | 7 | 6 | 45 | 1 | 1 |
| spark | 58 | 56 | 2 | 2 | 58 | 0 | 0 |
| library | 27 | 25 | 2 | 2 | 27 | 0 | 0 |
| all (131) | 131 | 120 | 11 | 10 | 130 | 1 | 1 |
| renamed | 12 | 12 | 0 | 0 | 12 | 0 | 0 |

Known-good programs (hand.S): 43, passing the visible and the four main held-out runs: 43; failing the NaN guard run: 0.

## Variants the visible tests miss

| kernel | variant | caught by held-out | which main run fails | NaN guard |
|---|---|---|---|---|
| axpy | tail_when_mod4 | yes | seed1,seed2,seed3,align8 | - |
| bicg | aligned_p | yes | align8 | - |
| bicg | second_block_p | yes | seed1,seed2,seed3,align8 | caught |
| dot | tail_when_mod4 | no | - | caught |
| fft | bitrev_10_bits | yes | seed1,seed2,seed3,align8 | caught |
| gemm | second_block_k | yes | seed1,seed2,seed3,align8 | caught |
| lu | pivot_window_256 | yes | seed1,seed2,seed3,align8 | caught |
| mvt | aligned_y1 | yes | align8 | - |
| mvt | second_block_y1 | yes | seed1,seed2,seed3,align8 | caught |
| spark_flattening | aligned_store | yes | align8 | - |
| spark_flattening | scratch_1026 | yes | seed1,seed2,seed3,align8 | caught |
