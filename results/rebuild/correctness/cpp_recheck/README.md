# C-preprocessor rescue

Sensitivity check of the .S convention (scripts/cpp_recheck.py): for every cell whose final round failed with a preprocessor error, the rounds that failed with it are rebuilt with '#' comment lines turned into '//' comments and checked as usual; a cell is rescued if one of those rounds then passes (upper bound). Run over all 8 runs on the recovered code. cpp_recheck.jsonl has one row per rebuilt round (730 rows), cpp_recheck.md the tables. The 609 rows that results/cpp_recheck/cpp_recheck.jsonl on main has for the same keys give identical verdicts (0 different); the other 121 rows are for runs main did not cover (desc_plan, desc_refplan, desc_lib) or cells that the time rule adds. The rescue flag per cell is used by strict_endpoint (field cpp_rescue); it does not change strict_ok.

## Command

```
nice -n 10 taskset -c 16-31 python3 scripts/cpp_recheck.py $R/<run>=$C/<run> (all 8 runs) --out results/rebuild/correctness/cpp_recheck --jobs 3 > cpp_recheck.md
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `results/rebuild/correctness/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- `<repository>/scripts/cpp_recheck.py`: 21264a36ce85e39653d017375d71ef9ffd5950f6eb5f41e624b9038592baaa1d
- `<repository>/results/cpp_recheck/cpp_recheck.jsonl`: 96444fc97bb36db5d8a2acef60bd1df94b6d72151da4be9df55d29bee62716e7

## Run

- date: 2026-12-04 12:11 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
