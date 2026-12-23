# Generated programs of the frozen runs

The code of every answer in the eight frozen runs (`freeze/results/<run>/calls/`): one file per record that has an
`asm_sha`, named `<cell>.r<round>.S` (`.c` in `desc_viac`). Made with

    python3 scripts/export_answers.py --sources "$HOME/llm-asm-*" --out answers

from the run directories that produced the records (`<worktree>/results/<run>/code/`).

- `<run>/manifest.csv`: one row per record with an `asm_sha`: cell, round, time, asm_sha, stage, `final` (1 = the
  final attempt of the cell, as `desc_repair.trajectories` picks it), status, file.
- Status `matched`: the code file of the run directory, unchanged. Its content (as stored, without the final newline,
  or right-stripped) has the record's `asm_sha` (first 12 hex digits of SHA-256, `gen_desc.sha`).
- Status `raw`: the code file had been overwritten by a later answer to the same cell and round. The code was
  extracted again from the saved reply (`raw/`) with `gen_desc.extract_asm` / `extract_c` and stored exactly as
  extracted; it has the record's `asm_sha`.
- Status `missing`: neither the code file nor the reply has this record's code (28 records, none of them a final
  attempt).
- When a cell and round were answered twice with different code, the second file is named
  `<cell>.r<round>.<asm_sha>.S`.
- `summary.md`: counts per run. `SHA256SUMS`: check with `cd answers && sha256sum -c SHA256SUMS`.

Every final attempt of every cell that produced code is here. Together with `kernels/desc/` this allows rebuilding and
re-testing every answer (held-out, poisoned registers, timing) without the original run directories.
