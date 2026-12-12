# tab:plan: pass rates without a plan, with the model's own plan and with the teacher plan

Command: `python3 scripts/tables_plan.py` (reads the frozen run records from `FREEZE_DIR`; default `freeze/`).

Inputs: `desc_full`, `desc_plan` and `desc_refplan` of the frozen records. Final attempt of a cell = the attempt that
finished last by its `time` field (`scripts/desc_repair.py`). Cells: those answered in all three runs (same model,
kernel, level, repeat), 3,360 = 7 models x 96 kernel-level pairs x 5 repeats (`cells.md`).

Pass rate on the visible tests, first try and after repair. Delta: difference to no plan in points; point estimates are
exact fractions, half-up rounding. 95% CI: bootstrap over kernels, paired by cell, 2000 resamples, seed 0 (Python
`random.Random`), kernels in sorted order, percentile with 2.5% cut from each tail (indices 50 and 1949 of the sorted
resamples).

Output: `tab_plan_rows.tex` (the rows of the table body).
