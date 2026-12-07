## Passing answers rechecked on held-out tests

control: rebuilt against the unchanged drivers; held-out: -DHELDOUT size tables, seeds 1-3, and seed 1 with every array 8 bytes past the 64-byte boundary. An answer fails held-out if any of the four runs fails. Answers whose control does not pass are left out of the held-out columns.

| model (run) | kernels | passing answers | pass again (control) | pass held-out | fail held-out | share | of these fail at held-out sizes/seeds | of these fail only misaligned | fail NaN guard only | fail held-out or NaN guard |
|---|---|---|---|---|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | textbook | 317 | 317 | 308 | 9 | 2.8% | 4 | 5 | 2 | 11 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | textbook | 439 | 439 | 435 | 4 | 0.9% | 1 | 3 | 0 | 4 |
| claude-haiku-5-5@thinking-on (desc_claude) | textbook | 479 | 479 | 479 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5-5@thinking-on (desc_claude) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_claude) | textbook | 477 | 477 | 477 | 0 | 0.0% | 0 | 0 | 2 | 2 |
| claude-opus-5@thinking-on (desc_claude) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 1 | 1 |
| claude-sonnet-5-5@thinking-on (desc_claude) | textbook | 476 | 476 | 476 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5@thinking-off (desc_claude) | textbook | 466 | 466 | 465 | 1 | 0.2% | 1 | 0 | 0 | 1 |
| claude-sonnet-5@thinking-on (desc_claude) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Qwen3.8-27B@reasoning-none (desc_full) | textbook | 163 | 163 | 155 | 8 | 4.9% | 1 | 7 | 0 | 8 |
| MiMo-V2.6-Pro-RL (desc_full) | textbook | 470 | 470 | 469 | 1 | 0.2% | 0 | 1 | 0 | 1 |
| DeepSeek-V4-Flash (desc_full) | textbook | 249 | 249 | 249 | 0 | 0.0% | 0 | 0 | 3 | 3 |
| Kimi-K3 (desc_full) | textbook | 479 | 479 | 479 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_full) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_full) | textbook | 307 | 307 | 303 | 4 | 1.3% | 4 | 0 | 3 | 7 |
| GLM-5.3-Flash (desc_full) | textbook | 402 | 402 | 396 | 6 | 1.5% | 6 | 0 | 2 | 8 |
| Qwen3.8-27B@reasoning-none (desc_lib) | library | 3 | 3 | 3 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| MiMo-V2.6-Pro-RL (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_lib) | library | 38 | 38 | 38 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-on (desc_lib) | library | 52 | 52 | 52 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-haiku-5-5@thinking-on (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5-5@thinking-on (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_lib) | library | 77 | 77 | 77 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5@thinking-on (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5-5@thinking-on (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5@thinking-off (desc_lib) | library | 67 | 67 | 67 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5@thinking-on (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| DeepSeek-V4-Flash (desc_lib) | library | 25 | 25 | 25 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3 (desc_lib) | library | 63 | 63 | 63 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_lib) | library | 80 | 80 | 80 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_lib) | library | 16 | 16 | 16 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| GLM-5.3-Flash (desc_lib) | library | 69 | 69 | 69 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Qwen3.8-27B@reasoning-none (desc_plan) | textbook | 75 | 75 | 72 | 3 | 4.0% | 0 | 3 | 1 | 4 |
| MiMo-V2.6-Pro-RL (desc_plan) | textbook | 478 | 478 | 478 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| DeepSeek-V4-Flash (desc_plan) | textbook | 235 | 235 | 232 | 3 | 1.3% | 3 | 0 | 0 | 3 |
| Kimi-K3 (desc_plan) | textbook | 479 | 479 | 479 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_plan) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_plan) | textbook | 317 | 317 | 313 | 4 | 1.3% | 3 | 1 | 4 | 8 |
| GLM-5.3-Flash (desc_plan) | textbook | 397 | 397 | 395 | 2 | 0.5% | 1 | 1 | 0 | 2 |
| Qwen3.8-27B@reasoning-none (desc_refplan) | textbook | 104 | 104 | 102 | 2 | 1.9% | 1 | 1 | 0 | 2 |
| MiMo-V2.6-Pro-RL (desc_refplan) | textbook | 478 | 478 | 478 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| DeepSeek-V4-Flash (desc_refplan) | textbook | 338 | 338 | 334 | 4 | 1.2% | 4 | 0 | 0 | 4 |
| Kimi-K3 (desc_refplan) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_refplan) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_refplan) | textbook | 407 | 407 | 405 | 2 | 0.5% | 2 | 0 | 1 | 3 |
| GLM-5.3-Flash (desc_refplan) | textbook | 464 | 464 | 460 | 4 | 0.9% | 4 | 0 | 1 | 5 |
| Qwen3.8-27B@reasoning-none (desc_spark) | spark | 3 | 3 | 3 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| MiMo-V2.6-Pro-RL (desc_spark) | spark | 177 | 177 | 177 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_spark) | spark | 21 | 21 | 20 | 1 | 4.8% | 1 | 0 | 0 | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_spark) | spark | 73 | 73 | 73 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-haiku-5-5@thinking-on (desc_spark) | spark | 178 | 178 | 178 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5-5@thinking-on (desc_spark) | spark | 175 | 175 | 175 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-opus-5@thinking-off (desc_spark) | spark | 160 | 160 | 159 | 1 | 0.6% | 1 | 0 | 0 | 1 |
| claude-opus-5@thinking-on (desc_spark) | spark | 180 | 180 | 180 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5-5@thinking-on (desc_spark) | spark | 180 | 180 | 180 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5@thinking-off (desc_spark) | spark | 133 | 133 | 133 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| claude-sonnet-5@thinking-on (desc_spark) | spark | 178 | 178 | 178 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| DeepSeek-V4-Flash (desc_spark) | spark | 30 | 30 | 30 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3 (desc_spark) | spark | 122 | 122 | 122 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_spark) | spark | 173 | 173 | 173 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_spark) | spark | 69 | 69 | 67 | 2 | 2.9% | 2 | 0 | 0 | 2 |
| GLM-5.3-Flash (desc_spark) | spark | 146 | 146 | 146 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Qwen3.8-27B@reasoning-low (desc_thinking) | textbook | 244 | 244 | 235 | 9 | 3.7% | 2 | 7 | 0 | 9 |
| Qwen3.8-27B@reasoning-none (desc_thinking) | textbook | 148 | 148 | 143 | 5 | 3.4% | 0 | 5 | 0 | 5 |
| MiMo-V2.6-Pro-RL (desc_thinking) | textbook | 96 | 96 | 94 | 2 | 2.1% | 1 | 1 | 0 | 2 |
| MiMo-V2.6-Pro-RL@reasoning-none (desc_thinking) | textbook | 327 | 327 | 318 | 9 | 2.8% | 2 | 7 | 1 | 10 |
| DeepSeek-V4-Flash (desc_thinking) | textbook | 264 | 264 | 263 | 1 | 0.4% | 1 | 0 | 2 | 3 |
| DeepSeek-V4-Flash@reasoning-medium (desc_thinking) | textbook | 464 | 464 | 460 | 4 | 0.9% | 4 | 0 | 0 | 4 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_thinking) | textbook | 65 | 65 | 65 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none (desc_thinking) | textbook | 65 | 65 | 59 | 6 | 9.2% | 4 | 2 | 3 | 9 |
| GLM-5.3-Flash (desc_thinking) | textbook | 86 | 86 | 83 | 3 | 3.5% | 2 | 1 | 0 | 3 |
| GLM-5.3-Flash@reasoning-none (desc_thinking) | textbook | 461 | 461 | 455 | 6 | 1.3% | 4 | 2 | 1 | 7 |
| Qwen3.8-27B@reasoning-none (desc_viac) | textbook | 477 | 477 | 477 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| MiMo-V2.6-Pro-RL (desc_viac) | textbook | 480 | 480 | 479 | 1 | 0.2% | 1 | 0 | 0 | 1 |
| DeepSeek-V4-Flash (desc_viac) | textbook | 474 | 474 | 474 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3 (desc_viac) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| Kimi-K3.1-Pro (desc_viac) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B (desc_viac) | textbook | 480 | 480 | 480 | 0 | 0.0% | 0 | 0 | 0 | 0 |
| GLM-5.3-Flash (desc_viac) | textbook | 478 | 478 | 477 | 1 | 0.2% | 1 | 0 | 0 | 1 |

## Held-out failures by how the answer passed

Does repair against the visible tests produce answers that fail more often on held-out tests?

| kernels | passed | answers | fail held-out | share | fail held-out or NaN guard | share |
|---|---|---|---|---|---|---|
| all | first try | 14833 | 48 | 0.32% | 62 | 0.42% |
| all | after repair | 5560 | 60 | 1.08% | 73 | 1.31% |
| library | first try | 684 | 0 | 0.00% | 0 | 0.00% |
| library | after repair | 286 | 0 | 0.00% | 0 | 0.00% |
| spark | first try | 1373 | 3 | 0.22% | 3 | 0.22% |
| spark | after repair | 625 | 1 | 0.16% | 1 | 0.16% |
| textbook | first try | 12776 | 45 | 0.35% | 59 | 0.46% |
| textbook | after repair | 4649 | 59 | 1.27% | 72 | 1.55% |

## Held-out failures by kernel

| kernel | set | passing answers (control) | fail held-out | share | fail NaN guard only |
|---|---|---|---|---|---|
| 2mm | textbook | 651 | 5 | 0.8% | 0 |
| 3mm | textbook | 651 | 0 | 0.0% | 0 |
| atax | textbook | 710 | 6 | 0.8% | 3 |
| axpy | textbook | 799 | 20 | 2.5% | 0 |
| bicg | textbook | 709 | 2 | 0.3% | 1 |
| cg | library | 204 | 0 | 0.0% | 0 |
| cholesky | library | 271 | 0 | 0.0% | 0 |
| dot | textbook | 758 | 10 | 1.3% | 7 |
| fft | library | 246 | 0 | 0.0% | 0 |
| gemm | textbook | 726 | 5 | 0.7% | 0 |
| gemver | textbook | 657 | 1 | 0.2% | 0 |
| gesummv | textbook | 680 | 2 | 0.3% | 8 |
| heat3d | textbook | 652 | 0 | 0.0% | 0 |
| histogram | textbook | 821 | 5 | 0.6% | 0 |
| jacobi1d | textbook | 758 | 5 | 0.7% | 0 |
| jacobi2d | textbook | 711 | 4 | 0.6% | 0 |
| lower_bound | textbook | 716 | 1 | 0.1% | 0 |
| lu | library | 249 | 0 | 0.0% | 0 |
| mvt | textbook | 743 | 1 | 0.1% | 4 |
| ni_faceflux | spark | 166 | 0 | 0.0% | 0 |
| ni_flattening | spark | 255 | 1 | 0.4% | 0 |
| nrm2 | textbook | 773 | 14 | 1.8% | 4 |
| popcount | textbook | 764 | 3 | 0.4% | 0 |
| prefix_sum | textbook | 774 | 2 | 0.3% | 0 |
| scal | textbook | 793 | 12 | 1.5% | 0 |
| sort8 | textbook | 709 | 0 | 0.0% | 0 |
| spark_cfldt | spark | 268 | 0 | 0.0% | 0 |
| spark_faceflux | spark | 158 | 0 | 0.0% | 0 |
| spark_flattening | spark | 243 | 1 | 0.4% | 0 |
| spark_riemann | spark | 207 | 1 | 0.5% | 0 |
| spark_rkupdate | spark | 246 | 0 | 0.0% | 0 |
| spark_shockdetect | spark | 245 | 1 | 0.4% | 0 |
| spark_weno | spark | 210 | 0 | 0.0% | 0 |
| spmv | textbook | 756 | 1 | 0.1% | 0 |
| syrk | textbook | 688 | 5 | 0.7% | 0 |
| trmm | textbook | 680 | 0 | 0.0% | 0 |
| trmv | textbook | 746 | 0 | 0.0% | 0 |

## Control mismatches (passed in the run, not when rebuilt)

| run | cell | control |
|---|---|---|

## Answers that fail held-out

| run | cell | passed | fails | failing sizes (first failing run) | first failure |
|---|---|---|---|---|---|
| desc_claude | axpy__L3__claude-haiku-4-5-20251001@thinking-off__rep1 | first try | all: wrong | 8 64 | size 8: fail y: 4/8 wrong, max abs err 34.83 |
| desc_claude | axpy__L3__claude-haiku-4-5-20251001@thinking-off__rep2 | after repair | all: wrong | 2 3 | size 2: fail y: 1/2 wrong, max abs err 1.215 |
| desc_claude | dot__L3__claude-haiku-4-5-20251001@thinking-off__rep0 | after repair | all: wrong | 8 64 | size 8: fail return value: 1/1 wrong, max abs err 48.9674 |
| desc_claude | dot__L3__claude-haiku-4-5-20251001@thinking-off__rep3 | first try | NaN guard only: wrong | 5 17 31 129 257 1021 4097 65537 1000003 | size 5: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | histogram__L0__claude-haiku-4-5-20251001@thinking-off__rep3 | after repair | misaligned only: crash |  |  |
| desc_claude | nrm2__L1__claude-haiku-4-5-20251001@thinking-off__rep1 | after repair | misaligned only: crash |  |  |
| desc_claude | nrm2__L2__claude-haiku-4-5-20251001@thinking-off__rep1 | after repair | misaligned only: crash |  |  |
| desc_claude | nrm2__L3__claude-haiku-4-5-20251001@thinking-off__rep0 | after repair | NaN guard only: wrong | 5 17 31 129 257 1021 4097 65537 1000003 | size 5: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | scal__L0__claude-haiku-4-5-20251001@thinking-off__rep3 | after repair | misaligned only: crash |  |  |
| desc_claude | scal__L2__claude-haiku-4-5-20251001@thinking-off__rep1 | first try | misaligned only: crash |  |  |
| desc_claude | scal__L2__claude-haiku-4-5-20251001@thinking-off__rep3 | after repair | all: wrong | 2 3 | size 2: fail x: 1/2 wrong, max abs err 3.4375 |
| desc_claude | dot__L0__claude-haiku-4-5-20251001@thinking-on__rep3 | after repair | misaligned only: crash |  |  |
| desc_claude | dot__L3__claude-haiku-4-5-20251001@thinking-on__rep3 | after repair | misaligned only: crash |  |  |
| desc_claude | nrm2__L0__claude-haiku-4-5-20251001@thinking-on__rep3 | after repair | misaligned only: crash |  |  |
| desc_claude | nrm2__L1__claude-haiku-4-5-20251001@thinking-on__rep4 | first try | all: wrong | 8 64 | size 8: fail return value: 1/1 wrong, max abs err 4.50393 |
| desc_claude | nrm2__L3__claude-opus-5@thinking-off__rep3 | first try | NaN guard only: wrong | 17 64 129 257 4097 65537 1000003 | size 17: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | nrm2__L3__claude-opus-5@thinking-off__rep4 | first try | NaN guard only: wrong | 17 64 129 257 4097 65537 1000003 | size 17: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | dot__L0__claude-opus-5@thinking-on__rep4 | first try | NaN guard only: wrong | 17 64 129 257 4097 65537 1000003 | size 17: fail return value: 1/1 wrong, max abs err nan |
| desc_claude | gemm__L1__claude-sonnet-5@thinking-off__rep3 | first try | all: wrong | 31x64x17 64x17x129 257x128x256 512x256x64 | size 31x64x17: fail C: 1984/1984 wrong, max abs err 3129.12 |
| desc_full | axpy__L0__Qwen_Qwen3.8-27B@reasoning-none__rep0 | after repair | misaligned only: crash |  |  |
| desc_full | axpy__L1__Qwen_Qwen3.8-27B@reasoning-none__rep4 | first try | all: crash |  |  |
| desc_full | dot__L1__Qwen_Qwen3.8-27B@reasoning-none__rep1 | after repair | misaligned only: crash |  |  |
| desc_full | dot__L3__Qwen_Qwen3.8-27B@reasoning-none__rep1 | after repair | misaligned only: crash |  |  |
| desc_full | histogram__L0__Qwen_Qwen3.8-27B@reasoning-none__rep3 | after repair | misaligned only: crash |  |  |
| desc_full | nrm2__L1__Qwen_Qwen3.8-27B@reasoning-none__rep3 | after repair | misaligned only: crash |  |  |
| desc_full | scal__L1__Qwen_Qwen3.8-27B@reasoning-none__rep0 | after repair | misaligned only: crash |  |  |
| desc_full | scal__L3__Qwen_Qwen3.8-27B@reasoning-none__rep3 | after repair | misaligned only: crash |  |  |
| desc_full | axpy__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL__rep2 | first try | misaligned only: crash |  |  |
| desc_full | atax__L3__deepseek-ai_DeepSeek-V4-Flash__rep1 | after repair | NaN guard only: wrong | 2x3 3x2 5x17 17x5 64x31 129x257 257x129 1021x515 2048x1031 | size 2x3: fail y: 3/3 wrong, max abs err nan |
| desc_full | dot__L0__deepseek-ai_DeepSeek-V4-Flash__rep4 | after repair | NaN guard only: wrong | 5 17 31 129 257 1021 4097 65537 1000003 | size 5: fail return value: 1/1 wrong, max abs err nan |
| desc_full | dot__L1__deepseek-ai_DeepSeek-V4-Flash__rep0 | first try | NaN guard only: wrong | 5 17 31 129 257 1021 4097 65537 1000003 | size 5: fail return value: 1/1 wrong, max abs err nan |
| desc_full | 2mm__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep3 | first try | all: wrong | 2x3x5x7 129x65x257x31 | size 2x3x5x7: fail D: 1/14 wrong, max abs err 119.61 |
| desc_full | atax__L0__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep1 | after repair | all: wrong | 31x64 1024x1024 | size 31x64: fail y: 64/64 wrong, max abs err 448.312 |
| desc_full | atax__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep2 | after repair | NaN guard only: wrong | 2x3 3x2 5x17 17x5 64x31 129x257 257x129 1021x515 2048x1031 | size 2x3: fail y: 3/3 wrong, max abs err nan |
| desc_full | axpy__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep1 | first try | all: crash |  |  |
| desc_full | gesummv__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep2 | after repair | NaN guard only: wrong | 2 3 5 17 31 129 257 1021 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_full | gesummv__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | after repair | NaN guard only: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_full | scal__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep0 | first try | all: wrong | 2 | size 2: fail x: write outside the array |
| desc_full | 2mm__L0__zai-org_GLM-5.3-Flash__rep1 | after repair | all: wrong | 2x3x5x7 | size 2x3x5x7: fail D: 14/14 wrong, max abs err 1163.49 |
| desc_full | gemm__L0__zai-org_GLM-5.3-Flash__rep3 | after repair | all: crash |  |  |
| desc_full | gemm__L3__zai-org_GLM-5.3-Flash__rep2 | after repair | all: crash |  |  |
| desc_full | gesummv__L2__zai-org_GLM-5.3-Flash__rep1 | first try | NaN guard only: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_full | jacobi2d__L2__zai-org_GLM-5.3-Flash__rep3 | first try | all: wrong | t2_n6 | size t2_n6: fail A: 16/36 wrong, max abs err 10.8166 |
| desc_full | mvt__L0__zai-org_GLM-5.3-Flash__rep4 | after repair | NaN guard only: wrong | 2 3 8 64 512 2048 | size 2: fail x1: 2/2 wrong, max abs err nan |
| desc_full | popcount__L3__zai-org_GLM-5.3-Flash__rep3 | after repair | all: wrong | 5 31 1021 | size 5: fail counts: 2/5 wrong, first at 2: got 789, want 28 |
| desc_full | prefix_sum__L0__zai-org_GLM-5.3-Flash__rep3 | first try | all: crash |  |  |
| desc_plan | atax__L3__Qwen_Qwen3.8-27B@reasoning-none__rep4 | after repair | misaligned only: crash |  |  |
| desc_plan | histogram__L0__Qwen_Qwen3.8-27B@reasoning-none__rep0 | after repair | misaligned only: crash |  |  |
| desc_plan | nrm2__L2__Qwen_Qwen3.8-27B@reasoning-none__rep0 | first try | misaligned only: crash |  |  |
| desc_plan | nrm2__L2__Qwen_Qwen3.8-27B@reasoning-none__rep1 | after repair | NaN guard only: wrong | 2 3 5 8 17 31 64 129 257 1021 4097 65537 1000003 | size 2: fail return value: 1/1 wrong, max abs err nan |
| desc_plan | jacobi1d__L1__deepseek-ai_DeepSeek-V4-Flash__rep3 | first try | all: wrong | t1_n4 | size t1_n4: fail A: 2/4 wrong, max abs err 4.5 |
| desc_plan | nrm2__L3__deepseek-ai_DeepSeek-V4-Flash__rep2 | first try | all: wrong | 64 | size 64: fail return value: 1/1 wrong, max abs err 0.00534981 |
| desc_plan | popcount__L1__deepseek-ai_DeepSeek-V4-Flash__rep2 | after repair | all: wrong | 5 31 1021 | size 5: fail counts: 2/5 wrong, first at 2: got 0, want 28 |
| desc_plan | bicg__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep1 | after repair | all: wrong | 3x2 | size 3x2: fail s: write outside the array |
| desc_plan | bicg__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | after repair | NaN guard only: wrong | 2x3 3x2 | size 2x3: fail q: 3/3 wrong, max abs err nan |
| desc_plan | dot__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep2 | after repair | some seeds: wrong | 3 | size 3: fail return value: 1/1 wrong, max abs err inf |
| desc_plan | dot__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep0 | after repair | all: wrong | 8 64 | size 8: fail return value: 1/1 wrong, max abs err 1.34 |
| desc_plan | gesummv__L0__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep0 | first try | NaN guard only: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_plan | gesummv__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep1 | after repair | NaN guard only: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_plan | histogram__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep2 | first try | misaligned only: crash |  |  |
| desc_plan | mvt__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | after repair | NaN guard only: wrong | 2 3 | size 2: fail x1: 2/2 wrong, max abs err nan |
| desc_plan | dot__L1__zai-org_GLM-5.3-Flash__rep0 | after repair | misaligned only: crash |  |  |
| desc_plan | lower_bound__L3__zai-org_GLM-5.3-Flash__rep1 | after repair | align8/seed1: wrong | 17x13 | size 17x13: fail idx: 1/13 wrong, first at 12: got 18, want 17 |
| desc_refplan | axpy__L1__Qwen_Qwen3.8-27B@reasoning-none__rep4 | after repair | all: wrong | 8 64 | size 8: fail y: write outside the array |
| desc_refplan | scal__L2__Qwen_Qwen3.8-27B@reasoning-none__rep4 | first try | misaligned only: crash |  |  |
| desc_refplan | atax__L1__deepseek-ai_DeepSeek-V4-Flash__rep0 | first try | all: wrong | 2x3 3x2 | size 2x3: fail y: 3/3 wrong, max abs err 633.765 |
| desc_refplan | gesummv__L1__deepseek-ai_DeepSeek-V4-Flash__rep1 | first try | all: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err 29.2693 |
| desc_refplan | syrk__L0__deepseek-ai_DeepSeek-V4-Flash__rep0 | after repair | all: wrong | 2x3 3x2 | size 2x3: fail C: 2/4 wrong, max abs err 160.372 |
| desc_refplan | syrk__L0__deepseek-ai_DeepSeek-V4-Flash__rep1 | first try | all: wrong | 2x3 3x2 | size 2x3: fail C: 2/4 wrong, max abs err 80.5549 |
| desc_refplan | gesummv__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | first try | NaN guard only: wrong | 2 3 5 17 31 129 257 1021 | size 2: fail y: 1/2 wrong, max abs err nan |
| desc_refplan | syrk__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | after repair | all: wrong | 2x3 3x2 | size 2x3: fail C: 1/4 wrong, max abs err 50.2862 |
| desc_refplan | syrk__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | first try | all: wrong | 2x3 3x2 | size 2x3: fail C: 1/4 wrong, max abs err 50.2862 |
| desc_refplan | 2mm__L1__zai-org_GLM-5.3-Flash__rep4 | first try | all: wrong | 2x3x5x7 129x65x257x31 | size 2x3x5x7: fail D: 4/14 wrong, max abs err 6625.42 |
| desc_refplan | 2mm__L2__zai-org_GLM-5.3-Flash__rep0 | first try | all: wrong | 2x3x5x7 129x65x257x31 | size 2x3x5x7: fail D: 14/14 wrong, max abs err 107620 |
| desc_refplan | gesummv__L1__zai-org_GLM-5.3-Flash__rep3 | first try | NaN guard only: wrong | 2 3 5 17 31 129 257 1021 | size 2: fail y: 1/2 wrong, max abs err nan |
| desc_refplan | gesummv__L2__zai-org_GLM-5.3-Flash__rep4 | after repair | all: wrong | 2 3 | size 2: fail y: 2/2 wrong, max abs err 93.5361 |
| desc_refplan | jacobi2d__L0__zai-org_GLM-5.3-Flash__rep2 | after repair | all: wrong | t2_n6 | size t2_n6: fail A: 16/36 wrong, max abs err 10.8166 |
| desc_spark | ni_flattening__L3__claude-haiku-4-5-20251001@thinking-off__rep4 | first try | all: crash |  |  |
| desc_spark | spark_riemann__L3__claude-opus-5@thinking-off__rep3 | first try | all: wrong | n65_nearfloor_hybrid_tiny n4099_nearfloor_hybrid_tiny | size n65_nearfloor_hybrid_tiny: fail flux: 290/330 wrong, max abs err 13.3872 |
| desc_spark | spark_flattening__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep0 | after repair | align8/seed1/seed3: wrong | n13_shock n127_tube | size n13_shock: fail flat: 1/13 wrong, max abs err 1 |
| desc_spark | spark_shockdetect__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B__rep4 | first try | align8/seed1/seed2: wrong | n65_noise | size n65_noise: fail shock: 1/65 wrong, first at 64: got 1, want 0 |
| desc_thinking | axpy__L0__Qwen_Qwen3.8-27B@reasoning-low__rep3 | after repair | misaligned only: crash |  |  |
| desc_thinking | axpy__L1__Qwen_Qwen3.8-27B@reasoning-low__rep1 | after repair | misaligned only: crash |  |  |
| desc_thinking | axpy__L2__Qwen_Qwen3.8-27B@reasoning-low__rep2 | after repair | misaligned only: crash |  |  |
| desc_thinking | dot__L2__Qwen_Qwen3.8-27B@reasoning-low__rep0 | after repair | misaligned only: crash |  |  |
| desc_thinking | nrm2__L0__Qwen_Qwen3.8-27B@reasoning-low__rep3 | after repair | misaligned only: crash |  |  |
| desc_thinking | nrm2__L3__Qwen_Qwen3.8-27B@reasoning-low__rep1 | after repair | misaligned only: crash |  |  |
| desc_thinking | scal__L1__Qwen_Qwen3.8-27B@reasoning-low__rep4 | after repair | misaligned only: crash |  |  |
| desc_thinking | scal__L2__Qwen_Qwen3.8-27B@reasoning-low__rep2 | after repair | all: crash |  |  |
| desc_thinking | scal__L3__Qwen_Qwen3.8-27B@reasoning-low__rep4 | after repair | all: crash |  |  |
| desc_thinking | axpy__L0__Qwen_Qwen3.8-27B@reasoning-none__rep4 | first try | misaligned only: crash |  |  |
| desc_thinking | axpy__L2__Qwen_Qwen3.8-27B@reasoning-none__rep4 | first try | misaligned only: crash |  |  |
| desc_thinking | axpy__L3__Qwen_Qwen3.8-27B@reasoning-none__rep3 | after repair | misaligned only: crash |  |  |
| desc_thinking | nrm2__L2__Qwen_Qwen3.8-27B@reasoning-none__rep0 | first try | misaligned only: crash |  |  |
| desc_thinking | prefix_sum__L1__Qwen_Qwen3.8-27B@reasoning-none__rep3 | first try | misaligned only: crash |  |  |
| desc_thinking | gemm__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL__rep1 | first try | all: wrong | 8x8x8 | size 8x8x8: fail C: 7/64 wrong, max abs err 709.714 |
| desc_thinking | mvt__L3__XiaomiMiMo_MiMo-V2.6-Pro-RL__rep0 | after repair | misaligned only: crash |  |  |
| desc_thinking | atax__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep3 | first try | all: wrong | 2x3 64x31 1021x515 2048x1031 | size 2x3: fail y: write outside the array |
| desc_thinking | axpy__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | first try | misaligned only: wrong | 31 1000003 | size 31: fail y: write outside the array |
| desc_thinking | axpy__L1__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | first try | misaligned only: crash |  |  |
| desc_thinking | axpy__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | after repair | all: wrong | 8 64 | size 8: fail y: write outside the array |
| desc_thinking | bicg__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep4 | after repair | misaligned only: crash |  |  |
| desc_thinking | gesummv__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | first try | NaN guard only: wrong | 2 3 5 17 31 129 257 1021 | size 2: fail y: 2/2 wrong, max abs err nan |
| desc_thinking | histogram__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | after repair | misaligned only: crash |  |  |
| desc_thinking | nrm2__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | first try | misaligned only: crash |  |  |
| desc_thinking | nrm2__L2__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep0 | first try | misaligned only: crash |  |  |
| desc_thinking | scal__L0__XiaomiMiMo_MiMo-V2.6-Pro-RL@reasoning-none__rep1 | after repair | misaligned only: wrong | 3 5 8 17 31 64 129 257 1021 4097 65537 1000003 | size 3: fail x: 1/3 wrong, max abs err 0.6925 |
| desc_thinking | atax__L3__deepseek-ai_DeepSeek-V4-Flash__rep2 | first try | NaN guard only: wrong | 2x3 3x2 5x17 17x5 64x31 129x257 257x129 1021x515 2048x1031 | size 2x3: fail y: 3/3 wrong, max abs err nan |
| desc_thinking | axpy__L1__deepseek-ai_DeepSeek-V4-Flash__rep2 | after repair | all: crash |  |  |
| desc_thinking | dot__L3__deepseek-ai_DeepSeek-V4-Flash__rep0 | first try | NaN guard only: wrong | 2 3 | size 2: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | atax__L2__deepseek-ai_DeepSeek-V4-Flash@reasoning-medium__rep2 | first try | all: wrong | 64x31 1021x515 2048x1031 | size 64x31: fail y: write outside the array |
| desc_thinking | axpy__L3__deepseek-ai_DeepSeek-V4-Flash@reasoning-medium__rep3 | first try | all: wrong | 8 64 | size 8: fail y: 8/8 wrong, max abs err 40.59 |
| desc_thinking | dot__L1__deepseek-ai_DeepSeek-V4-Flash@reasoning-medium__rep4 | first try | all: wrong | 64 | size 64: fail return value: 1/1 wrong, max abs err 5.31 |
| desc_thinking | jacobi2d__L1__deepseek-ai_DeepSeek-V4-Flash@reasoning-medium__rep0 | first try | all: wrong | t2_n6 | size t2_n6: fail A: 16/36 wrong, max abs err 10.8166 |
| desc_thinking | axpy__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep3 | after repair | misaligned only: crash |  |  |
| desc_thinking | dot__L0__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep1 | first try | NaN guard only: wrong | 3 5 17 31 129 257 1021 4097 65537 1000003 | size 3: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | jacobi1d__L0__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep1 | first try | all: wrong | t4_n17 t7_n65 t3_n65537 | size t4_n17: fail A: 8/17 wrong, max abs err 9.26144 |
| desc_thinking | jacobi1d__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep3 | after repair | all: wrong | t2_n6 t4_n17 t7_n65 t3_n65537 | size t2_n6: fail A: 4/6 wrong, max abs err 5.8363 |
| desc_thinking | jacobi1d__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep1 | after repair | all: wrong | t2_n6 | size t2_n6: fail A: 5/6 wrong, max abs err 11.5659 |
| desc_thinking | jacobi1d__L2__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep4 | after repair | all: wrong | t4_n17 t7_n65 t3_n65537 | size t4_n17: fail A: 8/17 wrong, max abs err 9.26144 |
| desc_thinking | mvt__L1__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep1 | after repair | NaN guard only: wrong | 3 31 | size 3: fail x1: 3/3 wrong, max abs err nan |
| desc_thinking | mvt__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep0 | after repair | NaN guard only: wrong | 2 3 5 17 31 129 257 1021 | size 2: fail x1: 2/2 wrong, max abs err nan |
| desc_thinking | nrm2__L3__nvidia_NVIDIA-Nemotron-3-Ultra-550B-A55B@reasoning-none__rep4 | after repair | misaligned only: crash | 31 64 129 257 1021 4097 65537 | size 31: fail return value: 1/1 wrong, max abs err 3.15554 |
| desc_thinking | jacobi2d__L3__zai-org_GLM-5.3-Flash__rep1 | after repair | all: wrong | t2_n6 | size t2_n6: fail A: 16/36 wrong, max abs err 10.8166 |
| desc_thinking | popcount__L0__zai-org_GLM-5.3-Flash__rep0 | after repair | all: wrong | 8 64 | size 8: fail counts: write outside the array |
| desc_thinking | scal__L3__zai-org_GLM-5.3-Flash__rep1 | first try | misaligned only: crash |  |  |
| desc_thinking | 2mm__L2__zai-org_GLM-5.3-Flash@reasoning-none__rep3 | first try | all: wrong | 31x64x17x33 129x65x257x31 256x257x128x129 | size 31x64x17x33: fail D: 31/1023 wrong, max abs err 518080 |
| desc_thinking | atax__L2__zai-org_GLM-5.3-Flash@reasoning-none__rep1 | after repair | misaligned only: crash |  |  |
| desc_thinking | axpy__L1__zai-org_GLM-5.3-Flash@reasoning-none__rep4 | first try | misaligned only: crash |  |  |
| desc_thinking | dot__L0__zai-org_GLM-5.3-Flash@reasoning-none__rep1 | first try | NaN guard only: wrong | 64 | size 64: fail return value: 1/1 wrong, max abs err nan |
| desc_thinking | gemm__L1__zai-org_GLM-5.3-Flash@reasoning-none__rep1 | first try | all: wrong | 31x64x17 129x257x65 257x128x256 512x256x64 | size 31x64x17: fail C: 992/1984 wrong, max abs err 4050.03 |
| desc_thinking | nrm2__L1__zai-org_GLM-5.3-Flash@reasoning-none__rep4 | first try | all: wrong | 8 64 | size 8: fail return value: 1/1 wrong, max abs err 0.399984 |
| desc_thinking | spmv__L0__zai-org_GLM-5.3-Flash@reasoning-none__rep1 | first try | align8/seed1/seed2: crash |  |  |
| desc_viac | gemver__L3__XiaomiMiMo_MiMo-V2.6-Pro-RL__rep0 | first try | all: wrong | 257 512 1021 2048 | size 257: fail w: 257/257 wrong, max abs err 3.44653e+07 |
| desc_viac | syrk__L3__zai-org_GLM-5.3-Flash__rep0 | first try | all: wrong | 129x65 257x256 512x257 | size 129x65: fail C: 8385/16641 wrong, max abs err 40516.3 |

