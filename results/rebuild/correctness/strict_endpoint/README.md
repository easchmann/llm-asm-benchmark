# Strict endpoint per cell

strict_endpoint.jsonl: one JSON line per requested cell (25,568 cells, eight runs); summary.md: per-variant strict rates and comparison with the paper's figure; paper_checks.md: every checked paper statement against the rebuilt value (41 of 49 equal, the 8 differences are listed in STATUS.md).

## Command

```
cd <repository> && python3 scripts/strict_endpoint.py --freeze $FREEZE_DIR --sizes results/rebuild/correctness/benchmark_sizes/sizes.jsonl --poison results/rebuild/correctness/poison/recheck.jsonl --heldout results/rebuild/correctness/heldout/heldout.csv --cpp results/rebuild/correctness/cpp_recheck/cpp_recheck.jsonl --paper-fig <paper>/figures/fig_pass.tex --out results/rebuild/correctness/strict_endpoint; then scripts/paper_checks.py with --endpoint/--sizes/--heldout/--poison/--mutants/--out paper_checks.md
```

## Inputs (SHA-256)

- `results/rebuild/correctness/benchmark_sizes/sizes.jsonl`: 7232d39dc7ecb260ea8a9e78686f0ff10c56f5b5cc20fc8dd2dc102a1d5400a1
- `results/rebuild/correctness/poison/recheck.jsonl`: f3cebe664a1740e02adfa2493b8b7a2e013feceffce4b53189d63fe5dd1f7024
- `results/rebuild/correctness/heldout/heldout.csv`: 3b626ffec21534be295ac4b7bacfd62390877390c58d7b88249c06e7fe32979b
- `results/rebuild/correctness/cpp_recheck/cpp_recheck.jsonl`: fb8d715e79e3a8cf4e1082dfd7e9d5de7b0d0cabde84f3704acbb4a1b83d55a7

## Run

- date: 2026-12-07 14:54 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit 69dbc91 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
