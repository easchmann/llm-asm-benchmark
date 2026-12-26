# Poisoned-register recheck

Poisoned-register recheck (scripts/check/poison_recheck.py: ymm8-15, bits 64-255 of ymm0-7, rax, r10, r11 filled with a NaN pattern before the call; control build with the unchanged headers) of every final passing answer of the 7 runs.

Coverage check of data/checks/seed/recheck/recheck.jsonl and data/checks/seed/recheck_lib/recheck.jsonl on main against the 18,395 final passing answers (final attempt by time): `coverage.csv` (column covered_on_main). Covered: 12,439 answers (desc_claude 4,094, desc_viac 3,349, desc_full 2,548, desc_thinking 2,145, desc_lib 303). NOT covered on main and rechecked here: 5,956 answers: desc_plan 2,461 and desc_refplan 2,751 (never rechecked on main), desc_lib 667, desc_thinking 75, desc_full 2 (GLM-5.3-Flash syrk L0 rep3, 3mm L3 rep4). `recheck.jsonl` = the rows taken over from main for covered answers plus the new rows; `recheck.md` = the tables of poison_recheck.py over all 7 runs.

Result: all 18,395 control builds pass; 26 final passing answers fail when poisoned (desc_claude 7, desc_full 5, desc_plan 6, desc_thinking 8, desc_viac 0, desc_refplan 0, desc_lib 0; see recheck.md for the list).

Rows taken over from the earlier recheck carry no hash of the code they were made with.

The application kernels (desc_spark) were later removed from this repository: their rows were dropped from the files here and the reports regenerated from the stored rows without rebuilding anything. The Inputs and Run sections below describe the run as made, with desc_spark included.

## Command

```
(coverage and seeding: python snippet in the rebuild, see coverage.csv; rows of data/checks/seed/recheck*/recheck.jsonl for covered answers copied into recheck.jsonl first)
python3 scripts/check/poison_recheck.py data/freeze/results/desc_full ... (all 7 runs, as in heldout) --out data/checks/poison --jobs 16 > recheck.md
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `<repository>/data/checks/seed/recheck/recheck.jsonl`: 423d65b892318cc05b675cf931d302b4b8f18dbba6a5c43a0cafd601850c8404
- `<repository>/data/checks/seed/recheck_lib/recheck.jsonl`: 8ecf6d327f10a7dad42f94f29c815f2e2d58671c0f004da1334097d66b603894
- `data/checks/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- `<repository>/scripts/poison_recheck.py`: 0141a3c5b224d6e21d6c5357f00c29a76e79dc7d771905d660bc5d90dd3d57f3

## Run

- date: 2026-12-04 11:58 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/lib/desc_repair.py `trajectories`, fixed in the worktree)
