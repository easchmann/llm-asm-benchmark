# Benchmark sizes (small and large) per final passing answer

sizes.jsonl: status at both sizes for every final passing answer (ok / ok_slow / crash / wrong_large) with its source (timing = main's timing rows of the harness before the held-out commit; check = correctness-only run here, nothing timed). checks.jsonl: the 4,806 distinct programs without timing rows, run in check mode (includes the 9 named programs; desc_plan and desc_refplan were never timed on main). long_checks.jsonl: the 68 distinct programs whose timing row was timeout, rerun in check mode without the timing limits: all 68 correct (ok_slow); the 9 slowest library fft programs needed more than the first 4 h limit and were rerun with 12 h.

## Command

```
cd <repository> && python3 -u scripts/bench_sizes.py --freeze $FREEZE_DIR --codes results/rebuild/correctness/answer_code --out results/rebuild/correctness/benchmark_sizes --jobs 14 --long-seconds 14400 (then the 9 timeouts: --jobs 9 --long-seconds 43200)
```

## Inputs (SHA-256)

- `results/rebuild/correctness/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606

## Run

- date: 2026-12-07 14:54 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit 69dbc91 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
