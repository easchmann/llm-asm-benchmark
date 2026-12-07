# Code-layout sensitivity (same machine code, different link address)

192 (program, size) pairs. Time ratio session 1 (unmatched layout) / session 2 (entry point at the perf_run.py address mod 64): median 1.000, min 0.976, max 1.518; outside +-5%: 6, outside +-10%: 4, outside +-20%: 4.

Instruction-count ratio: min 0.9998, max 1.0008 (the work is the same).

- LLM: 128 pairs, outside +-5%: 6, max |dev| 52%
- baseline: 64 pairs, outside +-5%: 0, max |dev| 3%

| ratio | kernel | size | program | pad (B) | entry mod 64 |
|---|---|---|---|---|---|
| 1.518 | gemm | small | Claude Opus 5.5 median | 32 | 3 |
| 1.347 | gemm | small | Kimi-K3 median | 32 | 3 |
| 1.226 | gemm | large | Claude Opus 5.5 median | 32 | 3 |
| 1.212 | gemm | large | Kimi-K3 median | 32 | 3 |
| 1.075 | gemm | large | Kimi-K3.1-Pro median | 32 | 16 |
| 1.060 | gemm | small | Kimi-K3.1-Pro median | 32 | 16 |
