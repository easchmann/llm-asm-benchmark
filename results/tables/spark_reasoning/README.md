# Reasoning and description level on the application kernels (RQ5)

Command: `python3 scripts/tables_spark_reasoning.py`

Input: `results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl` (strict endpoint per cell).

Output: `report.md` with
- thinking on - off for Sonnet 5, Opus 5 and Haiku 4.5: strict pass rate, first try and after repair, on the
  application kernels (`desc_spark`) and the textbook kernels (`desc_claude`). Paired by cell (kernel, level, repeat).
  95% CI: bootstrap over kernels, 2000 resamples, seed 0, kernels in sorted order, 2.5% cut from each tail;
- the first-try pass rate per description level over all cells of the 16 application variants: strict over all requested
  cells, and visible tests over the answered cells.

Point estimates are exact fractions; half-up rounding.
