# Faulty variants: detection by the visible and the held-out tests

Every known-good program (hand.S, 34) and every faulty variant (harness/kernels/*/mutants/*.S, 85: 73 on the textbook and library-grade kernels and 12 on the renamed kernels rn_*) built against the unchanged driver (visible tests) and the held-out drivers (seeds 1-3, misaligned, NaN guard). Files: mutants.jsonl (raw results), mutant_detection.csv (one row per variant), mutant_summary.md (counts and the list of the variants the visible tests miss), mutants.md (output of heldout_recheck.py --mutants).

Result: the visible tests detect 64 of the 73 variants and miss 9 (textbook 7 of 46, library-grade 2 of 27). The held-out tests (four main configurations) catch 8 of the 9 missed ones; the 9th (dot, tail_when_mod4) is caught only by the NaN guard run. Together visible and held-out main runs detect 72 of 73. All 34 known-good programs pass everything. The 12 variants of the renamed kernels are all detected by the visible tests.

The application kernels and their 58 variants were later removed from this repository; their rows were dropped from mutants.jsonl and mutants.md regenerated from the stored rows without rebuilding anything.

## Command

```
nice -n 10 taskset -c 16-31 python3 scripts/check/heldout_recheck.py --mutants --out data/checks/faulty_variants --jobs 3 > mutants.md
nice -n 10 taskset -c 16-31 python3 scripts/check/mutant_table.py --in data/checks/faulty_variants/mutants.jsonl --out data/checks/faulty_variants
```

## Inputs (SHA-256)

- `<repository>/scripts/heldout_recheck.py`: 9db9d1f4cb5bf7fc06800caa43a919007421daee941c459b0ae98a1748dc67c0
- `<repository>/scripts/mutant_table.py`: b615c811da458cc9da5234cb1d85fb706ab0f352209cbd278b28dc3f7df98e74
- `data/checks/faulty_variants/mutants.jsonl`: 4655c26de4961f3b8c51355548ddbef6d4f39c234d489fbd8e1519b83251a3e9
- harness/kernels/*/mutants/*.S and hand.S of the worktree (main)

## Run

- date: 2026-12-04 12:11 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit d84275b plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/lib/desc_repair.py `trajectories`, fixed in the worktree)
