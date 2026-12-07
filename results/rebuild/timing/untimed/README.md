# Passing programs that the main timings never collected (9)

Session 20261204T122224 (2026-12-04 12:22 JST), supercomp01a core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc 14.4.1-5,
clang 21.1.8; perf_run.py as in the main timings (60 s warm-up, both sizes with result check, gcc -O2 and the other
baselines of the 33 textbook and application kernels re-timed in the same session; Fortran baselines not built here).

Cells (final attempt = the one whose last record has the latest `time`):
- desc_thinking, GLM-5.3-Flash@reasoning-none: sort8 L0 rep0 (r0), trmm L0 rep4 (r2), trmm L1 rep4 (r0), trmm L3 rep4 (r1);
- desc_spark, Kimi-K3: spark_rkupdate L0 rep1, L1 rep1, L0 rep2, L2 rep2, L1 rep4 (all r0).

Commands:

    python3 scripts/untimed_answers.py --out . --list-all     # runs/<run>/calls/answers.jsonl, runs/<run>/code/*.S, extract.log
    flock $LOCK python3 scripts/perf_run.py runs/desc_thinking runs/desc_spark --kernels $(cat ../kernels_33.txt) --out perf
    python3 scripts/untimed_report.py . > report.md

The frozen records hold no reply text, so each reply was read from the raw file of the run directory it was written
to (~/llm-asm-newmodels, ~/llm-asm-spark), extracted with gen_desc.extract_asm, and checked against the record's `asm_sha`:
all 9 match. `--list-all` scans every frozen run: exactly these 9 passing cells have no program in the main timings
(5 are the Kimi-K3 cells where the file-order rule picks an older no_answer attempt; 4 are the GLM answers that arrived late).

`perf/` has the same format as results/perf (programs.jsonl with run names desc_thinking / desc_spark, timings.jsonl, run.log), so
it can be merged. All 9 are ok at both sizes (report.md: times, speed over gcc -O2 and -O3 of the session).
Counts: 8,201 -> 8,205 textbook and 1,993 -> 1,998 application, as in the paper. The 8,201 is reproduced as the passing assembly
cells of desc_claude, desc_full and desc_thinking (8,860) minus the desc_thinking cells of variants that desc_full has too
(default reasoning of MiMo, DeepSeek, Nemotron, GLM; Qwen no-reasoning): this subset gives exactly 8,201; the paper's own definition was not available.
