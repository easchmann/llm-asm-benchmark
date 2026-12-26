# Sampled estimate vs exact counts

Share of each run's failed attempts. Sampled: the judged sample (judge_sample.tsv) weighted up to all pending attempts of its run, using the current verdicts for the sample attempts; exact: every pending attempt judged. Differences in percentage points.

## Main category

|  | desc_full sampled | desc_full exact | desc_full diff | desc_plan sampled | desc_plan exact | desc_plan diff | desc_refplan sampled | desc_refplan exact | desc_refplan diff |
|---|---|---|---|---|---|---|---|---|---|
| A | 36.5 | 36.5 | +0.0 | 48.1 | 48.1 | -0.0 | 54.8 | 54.8 | -0.0 |
| B | 7.8 | 7.8 | +0.0 | 5.1 | 5.1 | -0.0 | 4.8 | 4.8 | -0.0 |
| C | 18.5 | 16.1 | -2.4 | 8.5 | 8.8 | +0.3 | 9.0 | 9.1 | +0.2 |
| D | 20.1 | 23.1 | +3.0 | 24.2 | 23.9 | -0.4 | 21.2 | 20.7 | -0.5 |
| E | 5.2 | 5.4 | +0.2 | 4.4 | 4.7 | +0.3 | 3.3 | 3.5 | +0.2 |
| F | 11.5 | 10.4 | -1.1 | 8.6 | 8.3 | -0.3 | 5.0 | 5.4 | +0.4 |
| X | 0.4 | 0.6 | +0.2 | 1.0 | 1.1 | +0.1 | 2.0 | 1.8 | -0.2 |

## Subtype (C-G, X)

|  | desc_full sampled | desc_full exact | desc_full diff | desc_plan sampled | desc_plan exact | desc_plan diff | desc_refplan sampled | desc_refplan exact | desc_refplan diff |
|---|---|---|---|---|---|---|---|---|---|
| C arg_registers | 5.5 | 4.3 | -1.2 | 3.7 | 2.9 | -0.8 | 0.1 | 0.2 | +0.1 |
| C callee_saved | 6.6 | 6.7 | +0.1 | 2.1 | 2.0 | -0.1 | 6.2 | 6.3 | +0.1 |
| C stack_alignment | 0.5 | 0.5 | +0.0 | 0.2 | 0.2 | +0.0 | 0.0 | 0.0 | +0.0 |
| C stack_args | 4.0 | 3.1 | -0.9 | 2.2 | 3.0 | +0.8 | 2.1 | 2.2 | +0.1 |
| C stack_pointer | 1.8 | 1.5 | -0.3 | 0.3 | 0.7 | +0.4 | 0.6 | 0.5 | -0.1 |
| D addressing | 1.3 | 2.9 | +1.6 | 2.2 | 1.5 | -0.7 | 2.9 | 3.0 | +0.1 |
| D aligned_access | 0.7 | 0.7 | +0.0 | 0.7 | 0.8 | +0.1 | 0.3 | 0.3 | +0.0 |
| D element_size | 0.0 | 0.2 | +0.2 | 0.0 | 0.0 | +0.0 | 0.7 | 0.8 | +0.1 |
| D flags_condition | 1.7 | 2.7 | +1.0 | 0.8 | 1.5 | +0.8 | 2.5 | 2.4 | -0.1 |
| D horizontal_reduction | 2.3 | 2.6 | +0.3 | 2.3 | 2.4 | +0.1 | 1.9 | 2.6 | +0.7 |
| D isa | 2.2 | 2.3 | +0.2 | 3.4 | 2.9 | -0.5 | 0.9 | 1.7 | +0.8 |
| D lane_order | 0.2 | 0.1 | -0.0 | 0.0 | 0.6 | +0.6 | 0.2 | 0.2 | -0.0 |
| D operand_order | 0.8 | 0.5 | -0.3 | 2.3 | 1.3 | -1.0 | 0.2 | 0.3 | +0.0 |
| D other_semantics | 0.3 | 0.8 | +0.5 | 0.8 | 0.8 | +0.0 | 0.1 | 0.4 | +0.2 |
| D packed_scalar | 1.2 | 0.9 | -0.2 | 1.1 | 0.8 | -0.3 | 0.0 | 0.1 | +0.1 |
| D reg_conflict | 6.3 | 6.0 | -0.3 | 9.1 | 8.5 | -0.6 | 11.2 | 8.6 | -2.6 |
| D shuffle_permute_blend | 1.3 | 1.7 | +0.3 | 0.9 | 1.6 | +0.7 | 0.2 | 0.4 | +0.1 |
| D vector_width | 1.8 | 1.7 | -0.1 | 0.6 | 1.3 | +0.6 | 0.0 | 0.0 | +0.0 |
| E small_n | 1.2 | 1.2 | +0.0 | 0.8 | 0.8 | +0.0 | 1.0 | 1.0 | +0.0 |
| E tail | 4.0 | 4.2 | +0.2 | 3.6 | 3.9 | +0.3 | 2.3 | 2.5 | +0.2 |
| F indexing | 5.0 | 3.5 | -1.5 | 3.7 | 3.0 | -0.7 | 2.3 | 2.1 | -0.2 |
| F initialization | 0.5 | 0.6 | +0.1 | 0.9 | 0.4 | -0.5 | 0.7 | 0.4 | -0.2 |
| F loop_bounds | 3.5 | 3.0 | -0.5 | 2.5 | 1.6 | -0.8 | 1.4 | 1.8 | +0.4 |
| F math | 1.7 | 1.9 | +0.3 | 0.6 | 1.7 | +1.1 | 0.2 | 0.6 | +0.4 |
| F other_algorithm | 0.5 | 1.0 | +0.5 | 0.5 | 0.9 | +0.5 | 0.2 | 0.1 | -0.1 |
| F stride | 0.2 | 0.1 | -0.1 | 0.3 | 0.1 | -0.2 | 0.0 | 0.3 | +0.3 |
| F update_order | 0.2 | 0.3 | +0.1 | 0.2 | 0.5 | +0.3 | 0.1 | 0.1 | -0.1 |
| X incomplete | 0.3 | 0.6 | +0.2 | 1.0 | 1.1 | +0.1 | 1.8 | 1.6 | -0.2 |
| X no_code | 0.0 | 0.0 | +0.0 | 0.0 | 0.0 | +0.0 | 0.1 | 0.1 | +0.0 |

