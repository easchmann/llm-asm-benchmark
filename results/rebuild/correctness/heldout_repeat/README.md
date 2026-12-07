# Held-out recheck repeated on the failing answers

heldout_repeat.csv: the 108 answers that fail the held-out tests and the 27 that fail only the NaN-guard run, each checked 3 more times (same build, same sandbox, 4 at a time); changed.csv: answers whose verdict differs from the cached one in any repetition (empty: no verdict changed); run.log. This tests whether the extra held-out failure of the rebuild could be a run-to-run effect: it is not, among the failing answers. Passing answers were not repeated.

## Command

```
cd <repository> && python3 -u scripts/heldout_repeat.py --endpoint results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl --heldout results/rebuild/correctness/heldout/heldout.csv --codes results/rebuild/correctness/answer_code --out results/rebuild/correctness/heldout_repeat --times 3 --jobs 4 --nan-only
```

## Inputs (SHA-256)

- `results/rebuild/correctness/heldout/heldout.csv`: 3b626ffec21534be295ac4b7bacfd62390877390c58d7b88249c06e7fe32979b

## Run

- date: 2026-12-07 14:16 JST
- host: supercomp02a.r-ccs27.riken.jp
- code: branch rebuild-cpu, commit 391bb19 plus the uncommitted state noted in the commit that follows this run
- final attempt of a cell = the attempt that finished last by its `time` field (scripts/desc_repair.py `trajectories`, fixed in the worktree)
