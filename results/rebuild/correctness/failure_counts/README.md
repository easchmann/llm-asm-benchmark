# Failure counts per run, model and category

Failed attempts of the final attempt of each cell, by category, first try (round 0) and all attempts, for the main set (desc_full/plan/refplan of Qwen3.8-27B, DeepSeek-V4-Flash, Kimi-K3, GLM-5.3-Flash), the new-model set (Nemotron-3-Ultra, MiMo-V2.6-Pro-RL, Kimi-K3.1-Pro) and the Claude set (desc_claude). Categories are the labels on main (rule labels and judge verdicts made BEFORE the re-judge of 1,239 attempts, which is lost and not redone). Files: failure_counts.md (tables), failure_counts.csv (long format), failed_attempts.csv (one row per failed attempt with its label), unlabelled.csv (failed attempts of the frozen records without a matching label), labels_without_attempt.csv (labels with no failed attempt in the frozen records), kappa.md (hand labels in labels.csv against the judge: n=42, raw agreement 86%, kappa 0.80).

## Command

```
nice -n 10 taskset -c 16-31 python3 scripts/failure_counts.py --freeze $FREEZE_DIR --errors results/error_analysis --out results/rebuild/correctness/failure_counts
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `<repository>/results/error_analysis/failures.csv`: 1c2af273d61a0849eb528c66476b77afacf72954bf6d525631a30b1571a8e08b
- `<repository>/results/error_analysis/new/failures.csv`: 6ff69992651ce0d0fa9700bfb486b4d36fe2471600ff9ebb0ad6342cd5a293e7
- `<repository>/results/error_analysis/claude/failures.csv`: 52989d3367633bc09d6e4a7a1678e46abfb6339fc542b4bbce0ff0e302192952
- `<repository>/results/error_analysis/judge.jsonl`: f8ce2b93ae664fb6eadea54b774563c0ebe8ad132079b1f150dc0b45e4e696ff
- `<repository>/results/error_analysis/new/judge.jsonl`: 3d2e45c023649c4d7d6bc0bd32565e038365a09a678f84a702fce0b6b42b24bb
- `<repository>/results/error_analysis/claude/judge.jsonl`: 4417a4de2e65363523ce0f29958febdfbc48d57b410af8b6d16d242312d23d6f
- `<repository>/results/error_analysis/labels.csv`: 1e69a5b625a35ec5b0b351b6d2e81b06137ba776374e25666dd2479827d17d93
- `<repository>/results/error_analysis/validation_sample.csv`: 021941abb496baf48f8edce99f4e54eabaedc434935f6499fea29f23cd4c25c9
- `<repository>/scripts/failure_counts.py`: 8a84f2d666516f912e70e61f4bf3974a49cd1e35114a422700eb1fa84bef24b7

## Run

- date: 2026-12-04 11:46 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d04de71 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
