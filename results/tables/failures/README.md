# Failure categories: tab:percell, tab:planfail, fig:failures and the shares in the text

Command: `python3 scripts/tables_failures.py` (reads `FREEZE_DIR` for the repair transitions; default `freeze/`).

Inputs: `results/error_analysis/failures.csv`, `results/error_analysis/new/failures.csv`,
`results/error_analysis/claude/failures.csv` (rule labels and judge verdicts as stored there) and the frozen run records.

Outputs: `tab_percell_rows.tex`, `tab_planfail_rows.tex`, `fig_failures_plots.tex` (rows and plot lines to paste into the
paper), `report.md` (shares, per-model breakdowns, judge counts, repair transitions and kernel-bootstrap intervals,
2000 resamples, seed 0, percentile). Half-up rounding.

The counts are over the labels, which include 8 failed attempts of re-asked cells that the frozen records no longer
contain (`results/rebuild/correctness/failure_counts/labels_without_attempt.csv`).
