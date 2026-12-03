# Failure classification

One main category per failed attempt; see prompts/error_rubric.md. A, B, X and the rule-based C/D/E come from the rules; every test failure the rules could not classify has a judge verdict (C-G, or X incomplete for a visibly unfinished draft), so all counts are exact. The earlier sample verdicts (judge_sample.tsv) were not blind, the rest were judged blind; sampled_vs_full.md compares the old sample estimate with these counts. Cells: count (share of the row's failed attempts).

## Main category by run

| run | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| desc_full | 3238 | 1183 (37%) | 253 (8%) | 521 (16%) | 749 (23%) | 175 (5%) | 337 (10%) | 20 (1%) |
| desc_plan | 3786 | 1822 (48%) | 192 (5%) | 334 (9%) | 903 (24%) | 177 (5%) | 316 (8%) | 42 (1%) |
| desc_refplan | 3133 | 1717 (55%) | 149 (5%) | 286 (9%) | 649 (21%) | 109 (3%) | 168 (5%) | 55 (2%) |

## Judged categories among all pending attempts (exact shares)

Pending attempts are the test failures the rules could not classify. Blind: verdicts given without seeing the model or run; the earlier sample verdicts were not blind.

| run | judged | blind | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|
| desc_full | 1346 | 1173 | 268 (20%) | 727 (54%) | 6 (0%) | 337 (25%) | 0 (0%) | 8 (1%) |
| desc_plan | 1462 | 1282 | 240 (16%) | 875 (60%) | 10 (1%) | 316 (22%) | 0 (0%) | 21 (1%) |
| desc_refplan | 910 | 713 | 81 (9%) | 640 (70%) | 6 (1%) | 168 (18%) | 0 (0%) | 15 (2%) |

## Main category by run and model

| run and model | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'Qwen/Qwen3.8-27B@reasoning-none') | 1479 | 791 (53%) | 61 (4%) | 231 (16%) | 286 (19%) | 12 (1%) | 83 (6%) | 15 (1%) |
| ('desc_full', 'deepseek-ai/DeepSeek-V4-Flash') | 1092 | 254 (23%) | 178 (16%) | 217 (20%) | 270 (25%) | 51 (5%) | 120 (11%) | 2 (0%) |
| ('desc_full', 'moonshotai/Kimi-K3') | 70 | 20 (29%) | 1 (1%) | 4 (6%) | 9 (13%) | 28 (40%) | 8 (11%) | 0 (0%) |
| ('desc_full', 'zai-org/GLM-5.3-Flash') | 597 | 118 (20%) | 13 (2%) | 69 (12%) | 184 (31%) | 84 (14%) | 126 (21%) | 3 (1%) |
| ('desc_plan', 'Qwen/Qwen3.8-27B@reasoning-none') | 2021 | 1381 (68%) | 99 (5%) | 125 (6%) | 317 (16%) | 18 (1%) | 48 (2%) | 33 (2%) |
| ('desc_plan', 'deepseek-ai/DeepSeek-V4-Flash') | 1068 | 286 (27%) | 74 (7%) | 162 (15%) | 341 (32%) | 64 (6%) | 133 (12%) | 8 (1%) |
| ('desc_plan', 'moonshotai/Kimi-K3') | 55 | 16 (29%) | 0 (0%) | 6 (11%) | 21 (38%) | 5 (9%) | 6 (11%) | 1 (2%) |
| ('desc_plan', 'zai-org/GLM-5.3-Flash') | 642 | 139 (22%) | 19 (3%) | 41 (6%) | 224 (35%) | 90 (14%) | 129 (20%) | 0 (0%) |
| ('desc_refplan', 'Qwen/Qwen3.8-27B@reasoning-none') | 1997 | 1395 (70%) | 59 (3%) | 155 (8%) | 286 (14%) | 21 (1%) | 43 (2%) | 38 (2%) |
| ('desc_refplan', 'deepseek-ai/DeepSeek-V4-Flash') | 751 | 176 (23%) | 83 (11%) | 124 (17%) | 260 (35%) | 33 (4%) | 62 (8%) | 13 (2%) |
| ('desc_refplan', 'moonshotai/Kimi-K3') | 18 | 9 (50%) | 1 (6%) | 0 (0%) | 2 (11%) | 3 (17%) | 2 (11%) | 1 (6%) |
| ('desc_refplan', 'zai-org/GLM-5.3-Flash') | 367 | 137 (37%) | 6 (2%) | 7 (2%) | 101 (28%) | 52 (14%) | 61 (17%) | 3 (1%) |

## Failed attempts per cell (kernel x level, all repeats and repair rounds) by run and model

| run and model | cells | failed | per cell | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|---|---|
| ('desc_plan', 'Qwen/Qwen3.8-27B@reasoning-none') | 96 | 2021 | 21.05 | 14.39 | 1.03 | 1.30 | 3.30 | 0.19 | 0.50 | 0.34 |
| ('desc_refplan', 'Qwen/Qwen3.8-27B@reasoning-none') | 96 | 1997 | 20.80 | 14.53 | 0.61 | 1.61 | 2.98 | 0.22 | 0.45 | 0.40 |
| ('desc_full', 'Qwen/Qwen3.8-27B@reasoning-none') | 96 | 1479 | 15.41 | 8.24 | 0.64 | 2.41 | 2.98 | 0.12 | 0.86 | 0.16 |
| ('desc_full', 'deepseek-ai/DeepSeek-V4-Flash') | 96 | 1092 | 11.38 | 2.65 | 1.85 | 2.26 | 2.81 | 0.53 | 1.25 | 0.02 |
| ('desc_plan', 'deepseek-ai/DeepSeek-V4-Flash') | 96 | 1068 | 11.12 | 2.98 | 0.77 | 1.69 | 3.55 | 0.67 | 1.39 | 0.08 |
| ('desc_refplan', 'deepseek-ai/DeepSeek-V4-Flash') | 96 | 751 | 7.82 | 1.83 | 0.86 | 1.29 | 2.71 | 0.34 | 0.65 | 0.14 |
| ('desc_plan', 'zai-org/GLM-5.3-Flash') | 96 | 642 | 6.69 | 1.45 | 0.20 | 0.43 | 2.33 | 0.94 | 1.34 | 0.00 |
| ('desc_full', 'zai-org/GLM-5.3-Flash') | 96 | 597 | 6.22 | 1.23 | 0.14 | 0.72 | 1.92 | 0.88 | 1.31 | 0.03 |
| ('desc_refplan', 'zai-org/GLM-5.3-Flash') | 96 | 367 | 3.82 | 1.43 | 0.06 | 0.07 | 1.05 | 0.54 | 0.64 | 0.03 |
| ('desc_full', 'moonshotai/Kimi-K3') | 96 | 70 | 0.73 | 0.21 | 0.01 | 0.04 | 0.09 | 0.29 | 0.08 | 0.00 |
| ('desc_plan', 'moonshotai/Kimi-K3') | 96 | 55 | 0.57 | 0.17 | 0.00 | 0.06 | 0.22 | 0.05 | 0.06 | 0.01 |
| ('desc_refplan', 'moonshotai/Kimi-K3') | 96 | 18 | 0.19 | 0.09 | 0.01 | 0.00 | 0.02 | 0.03 | 0.02 | 0.01 |

## Main category by run and level

| run and level | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'L0') | 768 | 278 (36%) | 55 (7%) | 145 (19%) | 174 (23%) | 38 (5%) | 70 (9%) | 8 (1%) |
| ('desc_full', 'L1') | 795 | 313 (39%) | 54 (7%) | 114 (14%) | 185 (23%) | 45 (6%) | 80 (10%) | 4 (1%) |
| ('desc_full', 'L2') | 856 | 306 (36%) | 77 (9%) | 128 (15%) | 212 (25%) | 50 (6%) | 81 (9%) | 2 (0%) |
| ('desc_full', 'L3') | 819 | 286 (35%) | 67 (8%) | 134 (16%) | 178 (22%) | 42 (5%) | 106 (13%) | 6 (1%) |
| ('desc_plan', 'L0') | 912 | 441 (48%) | 42 (5%) | 81 (9%) | 241 (26%) | 30 (3%) | 64 (7%) | 13 (1%) |
| ('desc_plan', 'L1') | 950 | 466 (49%) | 55 (6%) | 75 (8%) | 221 (23%) | 50 (5%) | 71 (7%) | 12 (1%) |
| ('desc_plan', 'L2') | 983 | 492 (50%) | 45 (5%) | 88 (9%) | 206 (21%) | 47 (5%) | 100 (10%) | 5 (1%) |
| ('desc_plan', 'L3') | 941 | 423 (45%) | 50 (5%) | 90 (10%) | 235 (25%) | 50 (5%) | 81 (9%) | 12 (1%) |
| ('desc_refplan', 'L0') | 758 | 408 (54%) | 43 (6%) | 66 (9%) | 142 (19%) | 33 (4%) | 46 (6%) | 20 (3%) |
| ('desc_refplan', 'L1') | 778 | 421 (54%) | 33 (4%) | 75 (10%) | 170 (22%) | 25 (3%) | 43 (6%) | 11 (1%) |
| ('desc_refplan', 'L2') | 788 | 430 (55%) | 35 (4%) | 75 (10%) | 164 (21%) | 31 (4%) | 36 (5%) | 17 (2%) |
| ('desc_refplan', 'L3') | 809 | 458 (57%) | 38 (5%) | 70 (9%) | 173 (21%) | 20 (2%) | 43 (5%) | 7 (1%) |

## Main category by run and kernel category

| run and kernel category | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'blas1') | 371 | 116 (31%) | 7 (2%) | 41 (11%) | 116 (31%) | 68 (18%) | 18 (5%) | 5 (1%) |
| ('desc_full', 'blas2') | 866 | 318 (37%) | 38 (4%) | 157 (18%) | 197 (23%) | 63 (7%) | 88 (10%) | 5 (1%) |
| ('desc_full', 'blas3') | 822 | 344 (42%) | 28 (3%) | 189 (23%) | 159 (19%) | 28 (3%) | 68 (8%) | 6 (1%) |
| ('desc_full', 'integer') | 272 | 95 (35%) | 21 (8%) | 29 (11%) | 87 (32%) | 4 (1%) | 36 (13%) | 0 (0%) |
| ('desc_full', 'irregular') | 343 | 124 (36%) | 6 (2%) | 77 (22%) | 96 (28%) | 1 (0%) | 36 (10%) | 3 (1%) |
| ('desc_full', 'stencil') | 564 | 186 (33%) | 153 (27%) | 28 (5%) | 94 (17%) | 11 (2%) | 91 (16%) | 1 (0%) |
| ('desc_plan', 'blas1') | 456 | 246 (54%) | 9 (2%) | 35 (8%) | 96 (21%) | 58 (13%) | 11 (2%) | 1 (0%) |
| ('desc_plan', 'blas2') | 1066 | 521 (49%) | 36 (3%) | 120 (11%) | 247 (23%) | 63 (6%) | 65 (6%) | 14 (1%) |
| ('desc_plan', 'blas3') | 948 | 474 (50%) | 51 (5%) | 114 (12%) | 192 (20%) | 30 (3%) | 69 (7%) | 18 (2%) |
| ('desc_plan', 'integer') | 354 | 158 (45%) | 18 (5%) | 5 (1%) | 115 (32%) | 15 (4%) | 41 (12%) | 2 (1%) |
| ('desc_plan', 'irregular') | 429 | 167 (39%) | 12 (3%) | 52 (12%) | 147 (34%) | 1 (0%) | 47 (11%) | 3 (1%) |
| ('desc_plan', 'stencil') | 533 | 256 (48%) | 66 (12%) | 8 (2%) | 106 (20%) | 10 (2%) | 83 (16%) | 4 (1%) |
| ('desc_refplan', 'blas1') | 387 | 283 (73%) | 6 (2%) | 11 (3%) | 49 (13%) | 21 (5%) | 12 (3%) | 5 (1%) |
| ('desc_refplan', 'blas2') | 1036 | 604 (58%) | 29 (3%) | 117 (11%) | 179 (17%) | 59 (6%) | 35 (3%) | 13 (1%) |
| ('desc_refplan', 'blas3') | 852 | 404 (47%) | 45 (5%) | 70 (8%) | 227 (27%) | 19 (2%) | 71 (8%) | 16 (2%) |
| ('desc_refplan', 'integer') | 129 | 64 (50%) | 1 (1%) | 9 (7%) | 49 (38%) | 0 (0%) | 5 (4%) | 1 (1%) |
| ('desc_refplan', 'irregular') | 228 | 110 (48%) | 8 (4%) | 55 (24%) | 46 (20%) | 0 (0%) | 9 (4%) | 0 (0%) |
| ('desc_refplan', 'stencil') | 501 | 252 (50%) | 60 (12%) | 24 (5%) | 99 (20%) | 10 (2%) | 36 (7%) | 20 (4%) |

## Main category by source

| source | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| judge | 3718 | 0 (0%) | 0 (0%) | 589 (16%) | 2242 (60%) | 22 (1%) | 821 (22%) | 44 (1%) |
| rule | 6439 | 4722 (73%) | 594 (9%) | 552 (9%) | 59 (1%) | 439 (7%) | 0 (0%) | 73 (1%) |

## Assembler errors (A) by subtype, run and model

|  | n | directive | intel_syntax | invalid_operand | operand_order | other_syntax | preprocessor | size_suffix | unknown_mnemonic |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'Qwen/Qwen3.8-27B@reasoning-none') | 791 | 17 (2%) | 134 (17%) | 470 (59%) | 6 (1%) | 13 (2%) | 61 (8%) | 75 (9%) | 15 (2%) |
| ('desc_full', 'deepseek-ai/DeepSeek-V4-Flash') | 254 | 1 (0%) | 15 (6%) | 198 (78%) | 1 (0%) | 6 (2%) | 28 (11%) | 1 (0%) | 4 (2%) |
| ('desc_full', 'moonshotai/Kimi-K3') | 20 | 2 (10%) | 1 (5%) | 12 (60%) | 0 (0%) | 0 (0%) | 1 (5%) | 4 (20%) | 0 (0%) |
| ('desc_full', 'zai-org/GLM-5.3-Flash') | 118 | 0 (0%) | 39 (33%) | 57 (48%) | 1 (1%) | 7 (6%) | 10 (8%) | 1 (1%) | 3 (3%) |
| ('desc_plan', 'Qwen/Qwen3.8-27B@reasoning-none') | 1381 | 32 (2%) | 116 (8%) | 975 (71%) | 13 (1%) | 26 (2%) | 70 (5%) | 51 (4%) | 98 (7%) |
| ('desc_plan', 'deepseek-ai/DeepSeek-V4-Flash') | 286 | 2 (1%) | 5 (2%) | 219 (77%) | 2 (1%) | 11 (4%) | 38 (13%) | 5 (2%) | 4 (1%) |
| ('desc_plan', 'moonshotai/Kimi-K3') | 16 | 0 (0%) | 2 (12%) | 8 (50%) | 0 (0%) | 3 (19%) | 3 (19%) | 0 (0%) | 0 (0%) |
| ('desc_plan', 'zai-org/GLM-5.3-Flash') | 139 | 4 (3%) | 48 (35%) | 65 (47%) | 0 (0%) | 4 (3%) | 11 (8%) | 1 (1%) | 6 (4%) |
| ('desc_refplan', 'Qwen/Qwen3.8-27B@reasoning-none') | 1395 | 23 (2%) | 424 (30%) | 735 (53%) | 5 (0%) | 13 (1%) | 72 (5%) | 45 (3%) | 78 (6%) |
| ('desc_refplan', 'deepseek-ai/DeepSeek-V4-Flash') | 176 | 2 (1%) | 10 (6%) | 125 (71%) | 0 (0%) | 3 (2%) | 29 (16%) | 4 (2%) | 3 (2%) |
| ('desc_refplan', 'moonshotai/Kimi-K3') | 9 | 0 (0%) | 1 (11%) | 1 (11%) | 0 (0%) | 2 (22%) | 1 (11%) | 4 (44%) | 0 (0%) |
| ('desc_refplan', 'zai-org/GLM-5.3-Flash') | 137 | 1 (1%) | 79 (58%) | 39 (28%) | 1 (1%) | 3 (2%) | 9 (7%) | 2 (1%) | 3 (2%) |

## C by subtype and run

|  | n | arg_registers | callee_saved | stack_alignment | stack_args | stack_pointer |
|---|---|---|---|---|---|---|
| desc_full | 521 | 138 (26%) | 217 (42%) | 17 (3%) | 99 (19%) | 50 (10%) |
| desc_plan | 334 | 111 (33%) | 76 (23%) | 9 (3%) | 112 (34%) | 26 (8%) |
| desc_refplan | 286 | 6 (2%) | 196 (69%) | 0 (0%) | 69 (24%) | 15 (5%) |

## D by subtype and run

|  | n | addressing | aligned_access | element_size | flags_condition | horizontal_reduction | isa | lane_order | operand_order | other_semantics | packed_scalar | reg_conflict | shuffle_permute_blend | vector_width |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | 749 | 95 (13%) | 22 (3%) | 7 (1%) | 86 (11%) | 84 (11%) | 76 (10%) | 4 (1%) | 16 (2%) | 26 (3%) | 30 (4%) | 194 (26%) | 54 (7%) | 55 (7%) |
| desc_plan | 903 | 56 (6%) | 30 (3%) | 1 (0%) | 58 (6%) | 90 (10%) | 108 (12%) | 21 (2%) | 51 (6%) | 30 (3%) | 29 (3%) | 321 (36%) | 60 (7%) | 48 (5%) |
| desc_refplan | 649 | 93 (14%) | 10 (2%) | 24 (4%) | 76 (12%) | 81 (12%) | 54 (8%) | 6 (1%) | 8 (1%) | 11 (2%) | 4 (1%) | 271 (42%) | 11 (2%) | 0 (0%) |

## E by subtype and run

|  | n | small_n | tail |
|---|---|---|---|
| desc_full | 175 | 39 (22%) | 136 (78%) |
| desc_plan | 177 | 30 (17%) | 147 (83%) |
| desc_refplan | 109 | 30 (28%) | 79 (72%) |

## F by subtype and run

|  | n | indexing | initialization | loop_bounds | math | other_algorithm | stride | update_order |
|---|---|---|---|---|---|---|---|---|
| desc_full | 337 | 112 (33%) | 20 (6%) | 97 (29%) | 63 (19%) | 33 (10%) | 3 (1%) | 9 (3%) |
| desc_plan | 316 | 112 (35%) | 17 (5%) | 62 (20%) | 66 (21%) | 35 (11%) | 5 (2%) | 19 (6%) |
| desc_refplan | 168 | 65 (39%) | 14 (8%) | 55 (33%) | 19 (11%) | 4 (2%) | 9 (5%) | 2 (1%) |

## Repair transitions: category at attempt k (rows) -> attempt k+1 (columns), weighted cells

| from \ to | n | A | B | C | D | E | F | X | pass | fixed | same category |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A | 4145 | 2487 | 132 | 298 | 555 | 71 | 130 | 30 | 442 | 442 (11%) | 2487 (60%) |
| B | 552 | 86 | 169 | 53 | 98 | 9 | 57 | 7 | 73 | 73 (13%) | 169 (31%) |
| C | 828 | 76 | 30 | 344 | 135 | 15 | 46 | 5 | 177 | 177 (21%) | 344 (42%) |
| D | 1627 | 168 | 41 | 110 | 735 | 50 | 98 | 15 | 410 | 410 (25%) | 735 (45%) |
| E | 374 | 18 | 3 | 9 | 22 | 89 | 8 | 0 | 225 | 225 (60%) | 89 (24%) |
| F | 620 | 42 | 12 | 26 | 80 | 36 | 193 | 3 | 228 | 228 (37%) | 193 (31%) |
| X | 105 | 52 | 5 | 10 | 20 | 1 | 4 | 5 | 8 | 8 (8%) | 5 (5%) |

## desc_full vs desc_plan vs desc_refplan on matched cells (same model, kernel, level, repeat)

1920 matched cells. Failed attempts per 100 cells (all attempts / first attempt only).

| category | desc_full | desc_plan | desc_refplan | refplan - full |
|---|---|---|---|---|
| A | 61.6 / 27.9 | 94.9 / 34.2 | 89.4 / 31.3 | 27.8 / 3.4 |
| B | 13.2 / 4.6 | 10.0 / 3.2 | 7.8 / 2.7 | -5.4 / -1.9 |
| C | 27.1 / 7.6 | 17.4 / 4.5 | 14.9 / 3.1 | -12.2 / -4.4 |
| D | 39.0 / 12.3 | 47.0 / 13.0 | 33.8 / 8.9 | -5.2 / -3.4 |
| E | 9.1 / 4.6 | 9.2 / 3.3 | 5.7 / 2.0 | -3.4 / -2.6 |
| F | 17.6 / 5.7 | 16.5 / 5.7 | 8.8 / 3.4 | -8.8 / -2.3 |
| X | 1.0 / 0.6 | 2.2 / 0.9 | 2.9 / 1.1 | 1.8 / 0.5 |

