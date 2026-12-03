# Failure classification

One main category per failed attempt; see prompts/error_rubric.md. A, B, X and the rule-based C/D/E come from the rules; every test failure the rules could not classify has a judge verdict (C-G, or X incomplete for a visibly unfinished draft), so all counts are exact. All verdicts were judged blind. Cells: count (share of the row's failed attempts).

## Main category by run

| run | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| desc_full | 1073 | 329 (31%) | 15 (1%) | 87 (8%) | 423 (39%) | 127 (12%) | 78 (7%) | 14 (1%) |
| desc_plan | 1025 | 421 (41%) | 15 (1%) | 52 (5%) | 375 (37%) | 90 (9%) | 59 (6%) | 13 (1%) |
| desc_refplan | 585 | 267 (46%) | 7 (1%) | 9 (2%) | 172 (29%) | 102 (17%) | 26 (4%) | 2 (0%) |

## Judged categories among all pending attempts (exact shares)

Pending attempts are the test failures the rules could not classify. Blind: verdicts given without seeing the model or run.

| run | judged | blind | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|
| desc_full | 562 | 562 | 53 (9%) | 420 (75%) | 7 (1%) | 78 (14%) | 0 (0%) | 4 (1%) |
| desc_plan | 466 | 466 | 27 (6%) | 372 (80%) | 4 (1%) | 59 (13%) | 0 (0%) | 4 (1%) |
| desc_refplan | 209 | 209 | 5 (2%) | 172 (82%) | 6 (3%) | 26 (12%) | 0 (0%) | 0 (0%) |

## Main category by run and model

| run and model | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 196 | 48 (24%) | 1 (1%) | 36 (18%) | 49 (25%) | 21 (11%) | 40 (20%) | 1 (1%) |
| ('desc_full', 'moonshotai/Kimi-K3.1-Pro') | 8 | 2 (25%) | 0 (0%) | 0 (0%) | 1 (12%) | 1 (12%) | 3 (38%) | 1 (12%) |
| ('desc_full', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 869 | 279 (32%) | 14 (2%) | 51 (6%) | 373 (43%) | 105 (12%) | 35 (4%) | 12 (1%) |
| ('desc_plan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 124 | 49 (40%) | 1 (1%) | 7 (6%) | 33 (27%) | 16 (13%) | 17 (14%) | 1 (1%) |
| ('desc_plan', 'moonshotai/Kimi-K3.1-Pro') | 8 | 5 (62%) | 0 (0%) | 0 (0%) | 2 (25%) | 0 (0%) | 1 (12%) | 0 (0%) |
| ('desc_plan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 893 | 367 (41%) | 14 (2%) | 45 (5%) | 340 (38%) | 74 (8%) | 41 (5%) | 12 (1%) |
| ('desc_refplan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 54 | 24 (44%) | 1 (2%) | 1 (2%) | 4 (7%) | 13 (24%) | 11 (20%) | 0 (0%) |
| ('desc_refplan', 'moonshotai/Kimi-K3.1-Pro') | 2 | 0 (0%) | 0 (0%) | 2 (100%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |
| ('desc_refplan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 529 | 243 (46%) | 6 (1%) | 6 (1%) | 168 (32%) | 89 (17%) | 15 (3%) | 2 (0%) |

## Failed attempts per cell (kernel x level, all repeats and repair rounds) by run and model

| run and model | cells | failed | per cell | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|---|---|
| ('desc_plan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 96 | 893 | 9.30 | 3.82 | 0.15 | 0.47 | 3.54 | 0.77 | 0.43 | 0.12 |
| ('desc_full', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 96 | 869 | 9.05 | 2.91 | 0.15 | 0.53 | 3.89 | 1.09 | 0.36 | 0.12 |
| ('desc_refplan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 96 | 529 | 5.51 | 2.53 | 0.06 | 0.06 | 1.75 | 0.93 | 0.16 | 0.02 |
| ('desc_full', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 96 | 196 | 2.04 | 0.50 | 0.01 | 0.38 | 0.51 | 0.22 | 0.42 | 0.01 |
| ('desc_plan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 96 | 124 | 1.29 | 0.51 | 0.01 | 0.07 | 0.34 | 0.17 | 0.18 | 0.01 |
| ('desc_refplan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 96 | 54 | 0.56 | 0.25 | 0.01 | 0.01 | 0.04 | 0.14 | 0.11 | 0.00 |
| ('desc_full', 'moonshotai/Kimi-K3.1-Pro') | 96 | 8 | 0.08 | 0.02 | 0.00 | 0.00 | 0.01 | 0.01 | 0.03 | 0.01 |
| ('desc_plan', 'moonshotai/Kimi-K3.1-Pro') | 96 | 8 | 0.08 | 0.05 | 0.00 | 0.00 | 0.02 | 0.00 | 0.01 | 0.00 |
| ('desc_refplan', 'moonshotai/Kimi-K3.1-Pro') | 96 | 2 | 0.02 | 0.00 | 0.00 | 0.02 | 0.00 | 0.00 | 0.00 | 0.00 |

## Main category by run and level

| run and level | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'L0') | 235 | 69 (29%) | 5 (2%) | 19 (8%) | 90 (38%) | 37 (16%) | 13 (6%) | 2 (1%) |
| ('desc_full', 'L1') | 278 | 80 (29%) | 4 (1%) | 26 (9%) | 109 (39%) | 37 (13%) | 18 (6%) | 4 (1%) |
| ('desc_full', 'L2') | 286 | 91 (32%) | 1 (0%) | 21 (7%) | 113 (40%) | 35 (12%) | 23 (8%) | 2 (1%) |
| ('desc_full', 'L3') | 274 | 89 (32%) | 5 (2%) | 21 (8%) | 111 (41%) | 18 (7%) | 24 (9%) | 6 (2%) |
| ('desc_plan', 'L0') | 250 | 99 (40%) | 5 (2%) | 24 (10%) | 89 (36%) | 22 (9%) | 8 (3%) | 3 (1%) |
| ('desc_plan', 'L1') | 245 | 104 (42%) | 6 (2%) | 12 (5%) | 77 (31%) | 25 (10%) | 17 (7%) | 4 (2%) |
| ('desc_plan', 'L2') | 281 | 108 (38%) | 3 (1%) | 10 (4%) | 117 (42%) | 24 (9%) | 18 (6%) | 1 (0%) |
| ('desc_plan', 'L3') | 249 | 110 (44%) | 1 (0%) | 6 (2%) | 92 (37%) | 19 (8%) | 16 (6%) | 5 (2%) |
| ('desc_refplan', 'L0') | 148 | 72 (49%) | 1 (1%) | 0 (0%) | 49 (33%) | 20 (14%) | 6 (4%) | 0 (0%) |
| ('desc_refplan', 'L1') | 130 | 66 (51%) | 2 (2%) | 1 (1%) | 35 (27%) | 22 (17%) | 3 (2%) | 1 (1%) |
| ('desc_refplan', 'L2') | 137 | 63 (46%) | 2 (1%) | 3 (2%) | 33 (24%) | 29 (21%) | 7 (5%) | 0 (0%) |
| ('desc_refplan', 'L3') | 170 | 66 (39%) | 2 (1%) | 5 (3%) | 55 (32%) | 31 (18%) | 10 (6%) | 1 (1%) |

## Main category by run and kernel category

| run and kernel category | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'blas1') | 102 | 27 (26%) | 1 (1%) | 18 (18%) | 22 (22%) | 32 (31%) | 2 (2%) | 0 (0%) |
| ('desc_full', 'blas2') | 286 | 77 (27%) | 3 (1%) | 20 (7%) | 116 (41%) | 44 (15%) | 25 (9%) | 1 (0%) |
| ('desc_full', 'blas3') | 294 | 73 (25%) | 6 (2%) | 34 (12%) | 129 (44%) | 22 (7%) | 22 (7%) | 8 (3%) |
| ('desc_full', 'integer') | 107 | 29 (27%) | 2 (2%) | 2 (2%) | 58 (54%) | 9 (8%) | 6 (6%) | 1 (1%) |
| ('desc_full', 'irregular') | 144 | 71 (49%) | 1 (1%) | 11 (8%) | 52 (36%) | 0 (0%) | 9 (6%) | 0 (0%) |
| ('desc_full', 'stencil') | 140 | 52 (37%) | 2 (1%) | 2 (1%) | 46 (33%) | 20 (14%) | 14 (10%) | 4 (3%) |
| ('desc_plan', 'blas1') | 68 | 43 (63%) | 0 (0%) | 0 (0%) | 16 (24%) | 8 (12%) | 1 (1%) | 0 (0%) |
| ('desc_plan', 'blas2') | 231 | 87 (38%) | 3 (1%) | 18 (8%) | 74 (32%) | 40 (17%) | 8 (3%) | 1 (0%) |
| ('desc_plan', 'blas3') | 257 | 69 (27%) | 4 (2%) | 27 (11%) | 93 (36%) | 27 (11%) | 29 (11%) | 8 (3%) |
| ('desc_plan', 'integer') | 121 | 32 (26%) | 0 (0%) | 2 (2%) | 81 (67%) | 2 (2%) | 4 (3%) | 0 (0%) |
| ('desc_plan', 'irregular') | 217 | 143 (66%) | 0 (0%) | 3 (1%) | 66 (30%) | 0 (0%) | 4 (2%) | 1 (0%) |
| ('desc_plan', 'stencil') | 131 | 47 (36%) | 8 (6%) | 2 (2%) | 45 (34%) | 13 (10%) | 13 (10%) | 3 (2%) |
| ('desc_refplan', 'blas1') | 70 | 37 (53%) | 1 (1%) | 2 (3%) | 13 (19%) | 17 (24%) | 0 (0%) | 0 (0%) |
| ('desc_refplan', 'blas2') | 229 | 115 (50%) | 0 (0%) | 3 (1%) | 70 (31%) | 37 (16%) | 4 (2%) | 0 (0%) |
| ('desc_refplan', 'blas3') | 138 | 57 (41%) | 1 (1%) | 2 (1%) | 33 (24%) | 31 (22%) | 13 (9%) | 1 (1%) |
| ('desc_refplan', 'integer') | 11 | 2 (18%) | 0 (0%) | 0 (0%) | 5 (45%) | 2 (18%) | 2 (18%) | 0 (0%) |
| ('desc_refplan', 'irregular') | 53 | 20 (38%) | 0 (0%) | 0 (0%) | 31 (58%) | 0 (0%) | 2 (4%) | 0 (0%) |
| ('desc_refplan', 'stencil') | 84 | 36 (43%) | 5 (6%) | 2 (2%) | 20 (24%) | 15 (18%) | 5 (6%) | 1 (1%) |

## Main category by source

| source | n | A | B | C | D | E | F | X |
|---|---|---|---|---|---|---|---|---|
| judge | 1237 | 0 (0%) | 0 (0%) | 85 (7%) | 964 (78%) | 17 (1%) | 163 (13%) | 8 (1%) |
| rule | 1446 | 1017 (70%) | 37 (3%) | 63 (4%) | 6 (0%) | 302 (21%) | 0 (0%) | 21 (1%) |

## Assembler errors (A) by subtype, run and model

|  | n | directive | intel_syntax | invalid_operand | operand_order | other_syntax | preprocessor | size_suffix | unknown_mnemonic |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_full', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 48 | 2 (4%) | 4 (8%) | 25 (52%) | 0 (0%) | 7 (15%) | 3 (6%) | 0 (0%) | 7 (15%) |
| ('desc_full', 'moonshotai/Kimi-K3.1-Pro') | 2 | 0 (0%) | 0 (0%) | 2 (100%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |
| ('desc_full', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 279 | 19 (7%) | 38 (14%) | 177 (63%) | 0 (0%) | 29 (10%) | 3 (1%) | 0 (0%) | 13 (5%) |
| ('desc_plan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 49 | 0 (0%) | 2 (4%) | 24 (49%) | 0 (0%) | 6 (12%) | 2 (4%) | 2 (4%) | 13 (27%) |
| ('desc_plan', 'moonshotai/Kimi-K3.1-Pro') | 5 | 1 (20%) | 0 (0%) | 4 (80%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |
| ('desc_plan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 367 | 8 (2%) | 43 (12%) | 188 (51%) | 1 (0%) | 94 (26%) | 6 (2%) | 1 (0%) | 26 (7%) |
| ('desc_refplan', 'XiaomiMiMo/MiMo-V2.6-Pro-RL') | 24 | 0 (0%) | 5 (21%) | 13 (54%) | 0 (0%) | 3 (12%) | 2 (8%) | 0 (0%) | 1 (4%) |
| ('desc_refplan', 'nvidia/NVIDIA-Nemotron-3-Ultra-550B-A55B') | 243 | 5 (2%) | 82 (34%) | 103 (42%) | 1 (0%) | 40 (16%) | 5 (2%) | 0 (0%) | 7 (3%) |

## C by subtype and run

|  | n | arg_registers | callee_saved | stack_alignment | stack_args | stack_pointer |
|---|---|---|---|---|---|---|
| desc_full | 87 | 44 (51%) | 31 (36%) | 5 (6%) | 7 (8%) | 0 (0%) |
| desc_plan | 52 | 19 (37%) | 20 (38%) | 4 (8%) | 7 (13%) | 2 (4%) |
| desc_refplan | 9 | 2 (22%) | 3 (33%) | 0 (0%) | 2 (22%) | 2 (22%) |

## D by subtype and run

|  | n | addressing | aligned_access | flags_condition | horizontal_reduction | isa | lane_order | operand_order | other_semantics | packed_scalar | reg_conflict | shuffle_permute_blend | vector_width |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_full | 423 | 31 (7%) | 3 (1%) | 132 (31%) | 37 (9%) | 40 (9%) | 4 (1%) | 26 (6%) | 3 (1%) | 1 (0%) | 114 (27%) | 24 (6%) | 8 (2%) |
| desc_plan | 375 | 18 (5%) | 3 (1%) | 34 (9%) | 26 (7%) | 71 (19%) | 2 (1%) | 51 (14%) | 3 (1%) | 1 (0%) | 135 (36%) | 29 (8%) | 2 (1%) |
| desc_refplan | 172 | 13 (8%) | 0 (0%) | 74 (43%) | 22 (13%) | 4 (2%) | 2 (1%) | 3 (2%) | 3 (2%) | 0 (0%) | 51 (30%) | 0 (0%) | 0 (0%) |

## E by subtype and run

|  | n | small_n | tail |
|---|---|---|---|
| desc_full | 127 | 42 (33%) | 85 (67%) |
| desc_plan | 90 | 35 (39%) | 55 (61%) |
| desc_refplan | 102 | 44 (43%) | 58 (57%) |

## F by subtype and run

|  | n | indexing | initialization | loop_bounds | math | other_algorithm | stride | update_order |
|---|---|---|---|---|---|---|---|---|
| desc_full | 78 | 32 (41%) | 8 (10%) | 18 (23%) | 7 (9%) | 3 (4%) | 2 (3%) | 8 (10%) |
| desc_plan | 59 | 19 (32%) | 6 (10%) | 22 (37%) | 5 (8%) | 2 (3%) | 0 (0%) | 5 (8%) |
| desc_refplan | 26 | 11 (42%) | 3 (12%) | 8 (31%) | 2 (8%) | 0 (0%) | 2 (8%) | 0 (0%) |

## Repair transitions: category at attempt k (rows) -> attempt k+1 (columns), weighted cells

| from \ to | n | A | B | C | D | E | F | X | pass | fixed | same category |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A | 982 | 250 | 8 | 27 | 234 | 68 | 26 | 4 | 365 | 365 (37%) | 250 (25%) |
| B | 37 | 2 | 2 | 2 | 17 | 4 | 1 | 0 | 9 | 9 (24%) | 2 (5%) |
| C | 120 | 3 | 0 | 31 | 22 | 8 | 5 | 0 | 51 | 51 (42%) | 31 (26%) |
| D | 702 | 52 | 8 | 14 | 334 | 27 | 14 | 5 | 248 | 248 (35%) | 334 (48%) |
| E | 250 | 13 | 0 | 4 | 18 | 73 | 0 | 1 | 141 | 141 (56%) | 73 (29%) |
| F | 143 | 4 | 0 | 3 | 9 | 5 | 16 | 1 | 105 | 105 (73%) | 16 (11%) |
| X | 26 | 4 | 1 | 0 | 10 | 2 | 3 | 2 | 4 | 4 (15%) | 2 (8%) |

## desc_full vs desc_plan vs desc_refplan on matched cells (same model, kernel, level, repeat)

1440 matched cells. Failed attempts per 100 cells (all attempts / first attempt only).

| category | desc_full | desc_plan | desc_refplan | refplan - full |
|---|---|---|---|---|
| A | 22.8 / 14.8 | 29.2 / 18.9 | 18.5 / 14.2 | -4.3 / -0.6 |
| B | 1.0 / 0.4 | 1.0 / 0.6 | 0.5 / 0.3 | -0.6 / -0.1 |
| C | 6.0 / 3.5 | 3.6 / 0.8 | 0.6 / 0.3 | -5.4 / -3.1 |
| D | 29.4 / 11.8 | 26.0 / 7.1 | 11.9 / 3.8 | -17.4 / -8.1 |
| E | 8.8 / 3.8 | 6.2 / 2.5 | 7.1 / 2.9 | -1.7 / -0.8 |
| F | 5.4 / 3.6 | 4.1 / 2.1 | 1.8 / 1.1 | -3.6 / -2.5 |
| X | 1.0 / 0.5 | 0.9 / 0.5 | 0.1 / 0.1 | -0.8 / -0.3 |

