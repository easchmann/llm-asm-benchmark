# Answer code of every answer in the freeze

The assembly (or C, for run desc_viac) of every answer in the frozen records of the 8 paper runs, 52,792 records.

IMPORTANT DEVIATION FROM THE TASK TEXT: the frozen records contain only the hash of the extracted code (`asm_sha`), not
the reply text, so the code cannot be extracted from the frozen record alone. The replies are read from the saved
replies (`results/<run>/raw/<cell>.r<round>.txt`) of the old working copies (`<repository>`, `-newmodels`,
`-claude`, `-controls`, `-plan`, `-spark`, `-lib`), extracted with the harness's own extractor (`gen_desc.extract_asm`;
`extract_c` for the C control) and accepted only when the hash of the extracted code equals the record's `asm_sha`.

Layout: `<run>/code/<cell>.r<round>.S|.c` (the layout `answer_file()` and `RECORDS=CODE` expect). `answers.csv` has one
row per record (status, source working copy, state of the old code file). `mismatches.csv` lists every record that
did not verify.

Result: 48,788 records verified (48,748 with code, hash identical; 40 are replies without any code block, which the extractor also finds empty, as the record without `asm_sha` says), 3,976 records without an answer (no code expected), 28 records not
recoverable (reply overwritten by a later attempt of the same cell and round; all 28 are non-final attempts, none is a
final answer, none passes). Old `code/` files: all match the verified code, except for the same 28 records. (Old files
are `code.rstrip()+"\n"`; their own hash differs from `asm_sha` when the reply ended with blank lines, which is why 13
final passing answers looked like mismatches under the hash comparison in `heldout_recheck.same_code`; that check was
widened in the worktree.) 18 records that share cell and round with a later attempt are stored as
`<cell>.r<round>.<sha>.S`; none of them is in a final attempt.

## Command

```
nice -n 10 taskset -c 16-31 python3 scripts/answer_code.py --freeze $FREEZE_DIR --runs desc_full desc_claude desc_thinking desc_viac desc_plan desc_refplan desc_spark desc_lib --sources <repository> ~/llm-asm-newmodels ~/llm-asm-claude ~/llm-asm-controls ~/llm-asm-plan ~/llm-asm-spark ~/llm-asm-lib --out results/rebuild/correctness/answer_code
(then the per-run folders were moved from code/<run> to <run>/code; scripts/answer_code.py now writes that layout directly)
```

## Inputs (SHA-256)

- `$FREEZE_DIR/SHA256SUMS`: 84e4d1be15ca93b7ba59ac753a5d9f10c3948bac835841f771145cbd19dab5af
- `$FREEZE_DIR/manifest.csv`: 4ef12627ece4c7eae3dcdd4c404358fb7af024710d1287ef75c4c4c7d9f0af90
- raw replies: results/<run>/raw/*.txt of the seven working copies listed above (read-only, not hashed individually; every extraction is verified against asm_sha)
- `<repository>/scripts/answer_code.py`: b76018166d02aa7b2504a966fff4cc0528c7fcb05c8233c36fda4af831b34456

## Run

- date: 2026-12-04 11:43 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d04de71 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
