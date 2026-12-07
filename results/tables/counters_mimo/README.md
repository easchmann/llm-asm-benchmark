# MiMo-V2.6-Pro-RL rows for tab:counters-o3

Selection (no timing): `counters_select.py --models mimo` (MiMo-V2.6-Pro-RL, desc_full). 8 kernels x (best, median) = 16 programs, all object files found, plus the same
baselines (gcc -O2/-O3/-O3 fast-math, clang -O3, OpenBLAS) = 55 entries; `selection.json`, `existing_counters.md`
(counters already in the main timings).

    cd results/tables/counters_mimo
    python3 -I <repository>/scripts/counters_select.py --perf results/perf --lib results/perf_lib --models mimo --out selection.json > existing_counters.md

Measurement (timing machine, under the timing lock), same settings as the rebuilt counter session:

    flock $LOCK python3 -I <repository>/scripts/counters_measure.py --sel selection.json --out perf --reps 2 --core 20
    python3 -I <repository>/scripts/counters_analyze.py --perf perf --sel selection.json --tex tables.tex > counters.md

The baselines are measured again in the same session, so the MiMo rows are relative to that session's gcc -O3 like the other
rows.

Run 2026-12-07 (session 20261207T115428, 577 usable measurements). The analysis was run with MiMo-V2.6-Pro-RL in counters_analyze.py's LLM list.
MiMo large, vs gcc -O3 (geomean over 8 kernels): best 5.36x fewer instructions, IPC 1.22x; median 3.13x and 1.42x; all inside
the paper ranges 3.1-6.3 / 1.0-1.4 / 2.5-5.4 / 1.0-1.6.
