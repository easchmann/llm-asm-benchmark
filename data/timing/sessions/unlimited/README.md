# Programs over 120 s, run without the limit

Session 20261204T145550 (2026-12-04 to 2026-12-08), one core under the timing lock. Code: `scripts/time/perf_unlimited.py`.
The script plans every passing program that timed out at 120 s in the main runs and runs it once at that size in the
harness's result-check mode (reference call, one call of the program, comparison).

- `run/plan.json`: the 65 planned programs; one timed-out library `fft` program has no passing cell and is not planned.
- `run/unlimited.jsonl`: one row per program (`status`, `wall_s` = process wall time).
- `run/timings.jsonl`: gcc -O2 reference timings of the same session, at the start and the end.
- `run/run.log`, `console.log`: progress.

Result: 65 of 65 finished, all `ok`.
- Textbook, large size: 22 programs (trmm 12, gemm 5, 2mm 2, lower_bound 2, 3mm 1), 0.3–17.9 min each.
- Library `fft`, large size: 43 programs, 37.2–154.4 min each (median 68.8 min). The gcc -O2 reference takes 94.2 ms
  (minimum over the session), so the programs are 2.4–9.8·10^4 times slower.
