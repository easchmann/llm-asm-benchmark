# Code layout (same machine code, two link addresses)

Two counter sessions on the 96 selected programs (selection in ../counters/selection.json), both 2 repetitions x 3 groups x 2 sizes,
supercomp01a core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc 14.4.1-5:
- `linked/` (2026-12-04 ~13:29-13:55): counter harness linked as it comes (`--no-pad`);
- `padded/` (~13:56-14:2x): padded so the entry point has the same address mod 64 as in the perf_run.py binaries.

    flock $LOCK python3 scripts/counters_measure.py --sel ../counters/selection.json --out linked --reps 2 --core 20 --no-pad
    flock $LOCK python3 scripts/counters_measure.py --sel ../counters/selection.json --out padded --reps 2 --core 20
    python3 scripts/layout_measure.py linked padded ../counters/selection.json > layout.md

## Result (layout.md)
192 (program, size) pairs: time ratio linked / padded median 1.000, range 0.976-1.518; 6 pairs outside +-5% (4 outside +-10%
and +-20%), all LLM answers (baselines: max 3%); instruction counts equal (0.9998-1.0008). The outliers are gemm (Opus 5.5 median,
Kimi-K3 median; up to 1.52x at the small size). Control: padded vs the padded session of ../counters: range 0.975-1.026, none outside +-5%.
