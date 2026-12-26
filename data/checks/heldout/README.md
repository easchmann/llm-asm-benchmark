# Held-out recheck of the final passing answers

Held-out recheck of every final passing answer of the 7 runs (textbook: desc_full, desc_claude, desc_thinking, desc_viac, desc_plan, desc_refplan; library: desc_lib): control build against the unchanged drivers, held-out build (-DHELDOUT) with seeds 1-3, the misaligned run (HELDOUT_ALIGN=8) and the NaN guard-zone run, exactly as scripts/check/heldout_recheck.py defines them. The final attempt of a cell is the one that finished last by its time field.

Files: heldout.jsonl (cache: one row per answer, all configurations), heldout.csv (one row per final passing answer: run, model, kernel set, kernel, level, cell, passed first try or after repair, control, heldout verdict, failure kind, NaN-guard-only flag), heldout.md (the tables the script prints).

Result: 18,395 final passing answers (17,425 textbook, 970 library). Every control build passes again (no control mismatch). Held-out failures (four main configurations): textbook 104 cells, library 0; further 27 textbook answers fail only the NaN guard-zone run (reported separately, not part of the held-out verdict). Counts are over cells (answers), not distinct programs.

The application kernels (desc_spark) were later removed from this repository: their rows were dropped from the files here and the reports regenerated from the stored rows without rebuilding anything. The Inputs and Run sections below describe the run as made, with desc_spark included.

Code files: data/answers/<run>/ (each file's hash is checked against the record by same_code). For 13 answers stored with status `raw` (re-extracted from the reply, see data/answers/README.md) the file
in data/answers/ ends in one more blank line than the file checked here, which gen_desc.py wrote as `asm.rstrip() + "\n"`;
without that line the hashes are those in heldout.jsonl, so the verdicts are those of the same code. A new check run
rebuilds them from the data/answers/ files and gives new cache keys for them.

## Command

```
python3 scripts/check/heldout_recheck.py data/freeze/results/desc_full data/freeze/results/desc_claude data/freeze/results/desc_thinking data/freeze/results/desc_viac data/freeze/results/desc_plan data/freeze/results/desc_refplan data/freeze/results/desc_lib --out data/checks/heldout --jobs 16 --csv data/checks/heldout/heldout.csv > data/checks/heldout/heldout.md
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `data/checks/answer_code/answers.csv`: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- `<repository>/scripts/heldout_recheck.py`: 9db9d1f4cb5bf7fc06800caa43a919007421daee941c459b0ae98a1748dc67c0
- `<repository>/scripts/desc_repair.py`: 8475e8e840f2981e2dedb7f8fea67d1f3bf31b4a5ffcdcc318f8d5ecf5369d3a
- `data/checks/heldout/heldout.jsonl`: 7897f972ee29363f52fbb80558f153c705c14891be7e6a17d08ef700336f3cd5

## Run

- date: 2026-12-04 11:55 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/lib/desc_repair.py `trajectories`, fixed in the worktree)
