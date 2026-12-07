# Held-out recheck of the final passing answers

Held-out recheck of every final passing answer of the 8 runs (textbook: desc_full, desc_claude, desc_thinking, desc_viac, desc_plan, desc_refplan; application: desc_spark; library: desc_lib): control build against the unchanged drivers, held-out build (-DHELDOUT) with seeds 1-3, the misaligned run (HELDOUT_ALIGN=8) and the NaN guard-zone run, exactly as scripts/heldout_recheck.py defines them. The final attempt of a cell is the one that finished last by its time field.

Files: heldout.jsonl (cache: one row per answer, all configurations), heldout.csv (one row per final passing answer: run, model, kernel set, kernel, level, cell, passed first try or after repair, control, heldout verdict, failure kind, NaN-guard-only flag), heldout.md (the tables the script prints).

Result: 20,393 final passing answers (17,425 textbook, 1,998 application, 970 library). Every control build passes again (no control mismatch). Held-out failures (four main configurations): textbook 104 cells, application 4, library 0; further 27 textbook answers fail only the NaN guard-zone run (reported separately, not part of the held-out verdict). Counts are over cells (answers), not distinct programs.

Code files: the recovered code of answer_code/ (each file's hash is checked against the record by same_code; the check was widened in the worktree to accept the trailing blank lines the reply had).

## Command

```
cd scripts; R=$FREEZE_DIR/results; C=results/rebuild/correctness/answer_code; O=results/rebuild/correctness/heldout
nice -n 10 taskset -c 16-31 python3 heldout_recheck.py $R/desc_full=$C/desc_full $R/desc_claude=$C/desc_claude $R/desc_thinking=$C/desc_thinking $R/desc_viac=$C/desc_viac $R/desc_plan=$C/desc_plan $R/desc_refplan=$C/desc_refplan $R/desc_spark=$C/desc_spark $R/desc_lib=$C/desc_lib --out $O --jobs 16 --csv $O/heldout.csv > $O/heldout.md
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `results/rebuild/correctness/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- `<repository>/scripts/heldout_recheck.py`: 9db9d1f4cb5bf7fc06800caa43a919007421daee941c459b0ae98a1748dc67c0
- `<repository>/scripts/desc_repair.py`: 8475e8e840f2981e2dedb7f8fea67d1f3bf31b4a5ffcdcc318f8d5ecf5369d3a
- `results/rebuild/correctness/heldout/heldout.jsonl`: 7897f972ee29363f52fbb80558f153c705c14891be7e6a17d08ef700336f3cd5

## Run

- date: 2026-12-04 11:55 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
