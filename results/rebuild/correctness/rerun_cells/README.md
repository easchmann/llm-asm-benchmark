# Cells with more than one attempt (lost reruns, not redone)

Cells of the 8 runs with two or more attempts in the frozen records (a first attempt that ended without an answer or was cut off, then a retry), which attempt the time rule and file order keep, and what the choice changes. Files: rerun_cells.csv (one row per cell, per attempt first/last time, round-0 stage, last stage, completeness), rerun_summary.md.

Findings that agree with the paper: 10 cells whose first answer was wrong and whose rerun passed on its first try, none the other way; Kimi-K3 first-try on the textbook kernels 87.1% kept vs 86.2% with the first answer; GLM-5.3-Flash on the library-grade kernels 26.2% vs 25.0%; all other variants change by at most 0.2 points.

What the lost reruns change in what can be rebuilt: the time rule and file order keep different attempts in 7 cells, all in desc_spark (the 5 Kimi-K3 spark_rkupdate cells and 2 cells of Qwen3.8-27B and GLM-5.3-Flash). The raw replies of 28 non-final attempts of re-asked cells were overwritten and are not recoverable (answer_code/mismatches.csv); their records are kept as they are. The labels on main include 8 failed attempts that the frozen records do not contain (failure_counts/labels_without_attempt.csv): 6 are round-0 attempts of Kimi-K3 or GLM-5.3-Flash cells and 2 are round-1 attempts of GLM-5.3-Flash cells. They fit the re-asked cells (their first answers would have been replaced), but this was not checked cell by cell.

## Command

```
nice -n 10 taskset -c 16-31 python3 scripts/rerun_cells.py --freeze $FREEZE_DIR --out results/rebuild/correctness/rerun_cells
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `<repository>/scripts/rerun_cells.py`: 9570ee4a0737695f34de3d38564f0502610e97ed7cd1e1c70a6f39333b9b5c0c

## Run

- date: 2026-12-04 11:46 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d04de71 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
