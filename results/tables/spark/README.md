# tab:spark and the drop of the application and library-grade kernels against the textbook kernels (RQ5)

Command: `python3 scripts/tables_spark.py` (about 5 minutes; most of it is the bootstrap).

Input: `results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl` (strict endpoint per cell). Textbook rates
come from `desc_full` (open-weight models) and `desc_claude` (Claude models), application rates from `desc_spark` and
library-grade rates from `desc_lib`.

Visible-test pass rates are over the answered cells and strict rates over all requested cells (unanswered cells fail).
Drop = rate on the set minus rate on the textbook kernels, in points; "mean over the variants" averages the per-variant
drops. 95% CI: the kernels of both sets are resampled independently, 2000 resamples, seed 0, kernels in sorted order,
2.5% cut from each tail (indices 50 and 1949). Point estimates are exact fractions; half-up rounding (halves away
from zero).

Outputs: `tab_spark_rows.tex` (table body rows), `report.md` (per-variant rates, drops with CIs, mean drops).
