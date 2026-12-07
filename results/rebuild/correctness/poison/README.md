# Poisoned-register recheck

Poisoned-register recheck (scripts/poison_recheck.py: ymm8-15, bits 64-255 of ymm0-7, rax, r10, r11 filled with a NaN pattern before the call; control build with the unchanged headers) of every final passing answer of the 8 runs.

Coverage check of results/recheck/recheck.jsonl and results/recheck_lib/recheck.jsonl on main against the 20,393 final passing answers (final attempt by time): `coverage.csv` (column covered_on_main). Covered: 14,430 answers (desc_claude 4,094, desc_viac 3,349, desc_full 2,548, desc_thinking 2,145, desc_spark 1,991, desc_lib 303). NOT covered on main and rechecked here: 5,963 answers: desc_plan 2,461 and desc_refplan 2,751 (never rechecked on main), desc_lib 667, desc_thinking 75, desc_spark 7 (the 5 Kimi-K3 spark_rkupdate programs and 2 others), desc_full 2 (GLM-5.3-Flash syrk L0 rep3, 3mm L3 rep4). `recheck.jsonl` = the rows taken over from main for covered answers plus the new rows; `recheck.md` = the tables of poison_recheck.py over all 8 runs.

Result: all 20,393 control builds pass; 26 final passing answers fail when poisoned (desc_claude 7, desc_full 5, desc_plan 6, desc_thinking 8, desc_viac 0, desc_refplan 0, desc_spark 0, desc_lib 0; see recheck.md for the list).

Rows taken over from main carry no hash of the code they were made with. `spot_check/spot_check.md`: a fresh recheck of 600 randomly chosen covered answers (seed 1) gives 0 different verdicts. Only a sample was rechecked fresh, so a stale row among the other 13,830 covered answers cannot be excluded by this check.

## Command

```
(coverage and seeding: python snippet in this README's task, see coverage.csv; rows of results/recheck*/recheck.jsonl for covered answers copied into recheck.jsonl first)
cd scripts; nice -n 10 taskset -c 16-31 python3 poison_recheck.py $R/desc_full=$C/desc_full ... (all 8 runs, RECORDS=CODE as in heldout) --out results/rebuild/correctness/poison --jobs 16 > recheck.md
nice -n 10 taskset -c 16-31 python3 poison_spotcheck.py --freeze $FREEZE_DIR --codes results/rebuild/correctness/answer_code --cache poison/recheck.jsonl --coverage poison/coverage.csv --out poison/spot_check --n 600
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `<repository>/results/recheck/recheck.jsonl`: 423d65b892318cc05b675cf931d302b4b8f18dbba6a5c43a0cafd601850c8404
- `<repository>/results/recheck_lib/recheck.jsonl`: 8ecf6d327f10a7dad42f94f29c815f2e2d58671c0f004da1334097d66b603894
- `results/rebuild/correctness/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- `<repository>/scripts/poison_recheck.py`: 0141a3c5b224d6e21d6c5357f00c29a76e79dc7d771905d660bc5d90dd3d57f3
- `<repository>/scripts/poison_spotcheck.py`: 2f9e292cca03e610394487069069246b867fb775a4aa5cb4c77c48374740ae6e

## Run

- date: 2026-12-04 11:58 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
