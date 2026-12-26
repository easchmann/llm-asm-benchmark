# Failure classification

One main category per failed attempt; see prompts/error_rubric.md. A, B, X and the rule-based C/D/E come from the rules; every test failure the rules could not classify has a judge verdict (C-G, or X incomplete for a visibly unfinished draft), so all counts are exact. All verdicts were judged blind. Cells: count (share of the row's failed attempts).

## Main category by run

| run | n | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|
| desc_claude | 1616 | 456 (28%) | 21 (1%) | 570 (35%) | 331 (20%) | 74 (5%) | 144 (9%) | 1 (0%) | 19 (1%) |

## Judged categories among all pending attempts (exact shares)

Pending attempts are the test failures the rules could not classify. Blind: verdicts given without seeing the model or run.

| run | judged | blind | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|
| desc_claude | 615 | 615 | 128 (21%) | 331 (54%) | 1 (0%) | 144 (23%) | 1 (0%) | 10 (2%) |

## Main category by run and model

| run and model | n | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-off') | 847 | 231 (27%) | 14 (2%) | 281 (33%) | 179 (21%) | 38 (4%) | 104 (12%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-on') | 330 | 130 (39%) | 1 (0%) | 77 (23%) | 99 (30%) | 13 (4%) | 10 (3%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-haiku-5-5@thinking-on') | 19 | 5 (26%) | 0 (0%) | 8 (42%) | 2 (11%) | 1 (5%) | 3 (16%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-opus-5-5@thinking-on') | 9 | 0 (0%) | 0 (0%) | 3 (33%) | 0 (0%) | 1 (11%) | 3 (33%) | 0 (0%) | 2 (22%) |
| ('desc_claude', 'claude-opus-5@thinking-off') | 96 | 13 (14%) | 0 (0%) | 54 (56%) | 15 (16%) | 8 (8%) | 6 (6%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-opus-5@thinking-on') | 7 | 2 (29%) | 0 (0%) | 2 (29%) | 0 (0%) | 1 (14%) | 1 (14%) | 0 (0%) | 1 (14%) |
| ('desc_claude', 'claude-sonnet-5-5@thinking-on') | 23 | 2 (9%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 7 (30%) | 0 (0%) | 14 (61%) |
| ('desc_claude', 'claude-sonnet-5@thinking-off') | 236 | 57 (24%) | 6 (3%) | 117 (50%) | 31 (13%) | 12 (5%) | 10 (4%) | 1 (0%) | 2 (1%) |
| ('desc_claude', 'claude-sonnet-5@thinking-on') | 49 | 16 (33%) | 0 (0%) | 28 (57%) | 5 (10%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |

## Failed attempts per cell (kernel x level, all repeats and repair rounds) by run and model

| run and model | cells | failed | per cell | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-off') | 96 | 847 | 8.82 | 2.41 | 0.15 | 2.93 | 1.86 | 0.40 | 1.08 | 0.00 | 0.00 |
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-on') | 96 | 330 | 3.44 | 1.35 | 0.01 | 0.80 | 1.03 | 0.14 | 0.10 | 0.00 | 0.00 |
| ('desc_claude', 'claude-sonnet-5@thinking-off') | 96 | 236 | 2.46 | 0.59 | 0.06 | 1.22 | 0.32 | 0.12 | 0.10 | 0.01 | 0.02 |
| ('desc_claude', 'claude-opus-5@thinking-off') | 96 | 96 | 1.00 | 0.14 | 0.00 | 0.56 | 0.16 | 0.08 | 0.06 | 0.00 | 0.00 |
| ('desc_claude', 'claude-sonnet-5@thinking-on') | 96 | 49 | 0.51 | 0.17 | 0.00 | 0.29 | 0.05 | 0.00 | 0.00 | 0.00 | 0.00 |
| ('desc_claude', 'claude-sonnet-5-5@thinking-on') | 96 | 23 | 0.24 | 0.02 | 0.00 | 0.00 | 0.00 | 0.00 | 0.07 | 0.00 | 0.15 |
| ('desc_claude', 'claude-haiku-5-5@thinking-on') | 96 | 19 | 0.20 | 0.05 | 0.00 | 0.08 | 0.02 | 0.01 | 0.03 | 0.00 | 0.00 |
| ('desc_claude', 'claude-opus-5-5@thinking-on') | 96 | 9 | 0.09 | 0.00 | 0.00 | 0.03 | 0.00 | 0.01 | 0.03 | 0.00 | 0.02 |
| ('desc_claude', 'claude-opus-5@thinking-on') | 96 | 7 | 0.07 | 0.02 | 0.00 | 0.02 | 0.00 | 0.01 | 0.01 | 0.00 | 0.01 |

## Main category by run and level

| run and level | n | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_claude', 'L0') | 378 | 112 (30%) | 4 (1%) | 144 (38%) | 72 (19%) | 18 (5%) | 28 (7%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'L1') | 398 | 111 (28%) | 6 (2%) | 140 (35%) | 86 (22%) | 13 (3%) | 38 (10%) | 0 (0%) | 4 (1%) |
| ('desc_claude', 'L2') | 420 | 109 (26%) | 6 (1%) | 143 (34%) | 86 (20%) | 22 (5%) | 42 (10%) | 0 (0%) | 12 (3%) |
| ('desc_claude', 'L3') | 420 | 124 (30%) | 5 (1%) | 143 (34%) | 87 (21%) | 21 (5%) | 36 (9%) | 1 (0%) | 3 (1%) |

## Main category by run and kernel category

| run and kernel category | n | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_claude', 'blas1') | 153 | 37 (24%) | 0 (0%) | 8 (5%) | 30 (20%) | 55 (36%) | 23 (15%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'blas2') | 394 | 138 (35%) | 3 (1%) | 159 (40%) | 82 (21%) | 8 (2%) | 1 (0%) | 0 (0%) | 3 (1%) |
| ('desc_claude', 'blas3') | 456 | 104 (23%) | 7 (2%) | 236 (52%) | 83 (18%) | 7 (2%) | 18 (4%) | 0 (0%) | 1 (0%) |
| ('desc_claude', 'integer') | 104 | 49 (47%) | 0 (0%) | 4 (4%) | 40 (38%) | 1 (1%) | 0 (0%) | 0 (0%) | 10 (10%) |
| ('desc_claude', 'irregular') | 296 | 77 (26%) | 0 (0%) | 126 (43%) | 53 (18%) | 1 (0%) | 35 (12%) | 0 (0%) | 4 (1%) |
| ('desc_claude', 'stencil') | 213 | 51 (24%) | 11 (5%) | 37 (17%) | 43 (20%) | 2 (1%) | 67 (31%) | 1 (0%) | 1 (0%) |

## Main category by source

| source | n | A | B | C | D | E | F | G | X |
|---|---|---|---|---|---|---|---|---|---|
| judge | 615 | 0 (0%) | 0 (0%) | 128 (21%) | 331 (54%) | 1 (0%) | 144 (23%) | 1 (0%) | 10 (2%) |
| rule | 1001 | 456 (46%) | 21 (2%) | 442 (44%) | 0 (0%) | 73 (7%) | 0 (0%) | 0 (0%) | 9 (1%) |

## Assembler errors (A) by subtype, run and model

|  | n | directive | intel_syntax | invalid_operand | operand_order | other_syntax | preprocessor | size_suffix | unknown_mnemonic |
|---|---|---|---|---|---|---|---|---|---|
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-off') | 231 | 2 (1%) | 126 (55%) | 84 (36%) | 0 (0%) | 2 (1%) | 10 (4%) | 0 (0%) | 7 (3%) |
| ('desc_claude', 'claude-haiku-4-5-20251001@thinking-on') | 130 | 2 (2%) | 109 (84%) | 13 (10%) | 1 (1%) | 0 (0%) | 4 (3%) | 0 (0%) | 1 (1%) |
| ('desc_claude', 'claude-haiku-5-5@thinking-on') | 5 | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 4 (80%) | 1 (20%) | 0 (0%) |
| ('desc_claude', 'claude-opus-5@thinking-off') | 13 | 0 (0%) | 2 (15%) | 2 (15%) | 0 (0%) | 1 (8%) | 4 (31%) | 4 (31%) | 0 (0%) |
| ('desc_claude', 'claude-opus-5@thinking-on') | 2 | 0 (0%) | 2 (100%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-sonnet-5-5@thinking-on') | 2 | 0 (0%) | 0 (0%) | 2 (100%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |
| ('desc_claude', 'claude-sonnet-5@thinking-off') | 57 | 0 (0%) | 3 (5%) | 42 (74%) | 0 (0%) | 2 (4%) | 8 (14%) | 0 (0%) | 2 (4%) |
| ('desc_claude', 'claude-sonnet-5@thinking-on') | 16 | 0 (0%) | 15 (94%) | 1 (6%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) | 0 (0%) |

## C by subtype and run

|  | n | arg_registers | callee_saved | stack_alignment | stack_args | stack_pointer |
|---|---|---|---|---|---|---|
| desc_claude | 570 | 62 (11%) | 435 (76%) | 2 (0%) | 59 (10%) | 12 (2%) |

## D by subtype and run

|  | n | addressing | element_size | flags_condition | horizontal_reduction | lane_order | operand_order | other_semantics | packed_scalar | reg_conflict | shuffle_permute_blend |
|---|---|---|---|---|---|---|---|---|---|---|---|
| desc_claude | 331 | 40 (12%) | 3 (1%) | 182 (55%) | 15 (5%) | 3 (1%) | 4 (1%) | 2 (1%) | 5 (2%) | 72 (22%) | 5 (2%) |

## E by subtype and run

|  | n | small_n | tail |
|---|---|---|---|
| desc_claude | 74 | 28 (38%) | 46 (62%) |

## F by subtype and run

|  | n | indexing | initialization | loop_bounds | math | other_algorithm | update_order |
|---|---|---|---|---|---|---|---|
| desc_claude | 144 | 19 (13%) | 5 (3%) | 67 (47%) | 9 (6%) | 29 (20%) | 15 (10%) |

## Repair transitions: category at attempt k (rows) -> attempt k+1 (columns), weighted cells

| from \ to | n | A | B | C | D | E | F | G | X | pass | fixed | same category |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A | 444 | 72 | 7 | 77 | 51 | 6 | 14 | 0 | 1 | 216 | 216 (49%) | 72 (16%) |
| B | 21 | 0 | 0 | 3 | 0 | 0 | 4 | 0 | 0 | 14 | 14 (67%) | 0 (0%) |
| C | 503 | 7 | 1 | 143 | 32 | 2 | 22 | 0 | 0 | 296 | 296 (59%) | 143 (28%) |
| D | 239 | 10 | 0 | 35 | 91 | 2 | 7 | 1 | 0 | 93 | 93 (39%) | 91 (38%) |
| E | 57 | 3 | 0 | 2 | 1 | 18 | 0 | 0 | 0 | 33 | 33 (58%) | 18 (32%) |
| F | 108 | 4 | 0 | 4 | 10 | 3 | 39 | 0 | 0 | 48 | 48 (44%) | 39 (36%) |
| G | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 (0%) | 0 (0%) |
| X | 17 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 3 | 13 | 13 (76%) | 3 (18%) |

