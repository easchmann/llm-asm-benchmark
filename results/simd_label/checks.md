# Checks

## 1. Method check on the 24 reference kernels (`work/reference.jsonl`, `scripts/simd_reference.py`, large size)

- gcc -O2 (both `-march=x86-64` and `-march=x86-64-v3`): 48 of 48 builds have no executed packed instruction. All come out scalar, as the paper says.
- gcc -O3 -march=native against gcc's own report (`-fopt-info-vec-optimized`, column "gcc loops"): kernels where gcc vectorised the hot loop come out vectorised
  (axpy, scal, gemm, syrk, heat3d, jacobi1d/2d: share 0.98-1.00); kernels with no vectorised loop come out scalar with static packed 0 (2mm, 3mm, bicg, gesummv, mvt, trmm, trmv, histogram,
  lower_bound, prefix_sum, sort8, spmv). The mixed cases were looked at by hand (executed counts): atax and gemver have one vectorised loop nest of several (the others are in-order reductions or
  strided), shares 0.11 and 0.08; dot and nrm2 vectorise only the multiply, the adds stay scalar in order without -ffast-math (4 scalar adds per packed multiply, share 0.20),
  and with -ffast-math the share is 1.00. In all of them the label follows what gcc did.
- clang -O3: 2mm has 5 packed instructions in the object file and executes none of them in the function (share 0.00); popcount (vectorised, share 1.00) is the opposite case. These are the cases the static label cannot see.

| kernel | O2 scalar | O2 v3 | O3 native: share / width / static packed / gcc loops vectorised | O3 fast-math | clang O3 |
|---|---|---|---|---|---|
| 2mm | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 5) |
| 3mm | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| atax | 0.00 | 0.00 | 0.11 / 256 / 2 / 2 | 0.11 | 0.20 (static 5) |
| axpy | 0.00 | 0.00 | 1.00 / 256 / 2 / 2 | 1.00 | 1.00 (static 5) |
| bicg | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| dot | 0.00 | 0.00 | 0.20 / 256 / 1 / 1 | 1.00 | 0.00 (static 0) |
| gemm | 0.00 | 0.00 | 1.00 / 256 / 4 / 4 | 1.00 | 1.00 (static 16) |
| gemver | 0.00 | 0.00 | 0.08 / 256 / 6 / 4 | 0.08 | 0.11 (static 9) |
| gesummv | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| heat3d | 0.00 | 0.00 | 1.00 / 256 / 40 / 4 | 1.00 | 1.00 (static 20) |
| histogram | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| jacobi1d | 0.00 | 0.00 | 1.00 / 256 / 12 / 4 | 1.00 | 1.00 (static 6) |
| jacobi2d | 0.00 | 0.00 | 1.00 / 256 / 20 / 4 | 1.00 | 0.99 (static 20) |
| lower_bound | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| mvt | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| nrm2 | 0.00 | 0.00 | 0.20 / 256 / 1 / 1 | 1.00 | 0.00 (static 0) |
| popcount | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 1.00 (static 20) |
| prefix_sum | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| scal | 0.00 | 0.00 | 1.00 / 256 / 2 / 2 | 1.00 | 1.00 (static 5) |
| sort8 | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |
| spmv | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.91 | 0.00 (static 0) |
| syrk | 0.00 | 0.00 | 0.98 / 256 / 4 / 4 | 0.98 | 0.00 (static 16) |
| trmm | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 5) |
| trmv | 0.00 | 0.00 | 0.00 / 0 / 0 / 0 | 0.00 | 0.00 (static 0) |

## 2. Hand inspection (`scripts/simd_inspect.py`, most executed instructions of the function; lists in `work/inspect_list2.json`, profiles in `work/inspect2/<i>.txt`)

Random sample: 30 strict-correct programs, `random.Random(20261204).sample` over the cell-sorted list (same 30 before and after the counting fix).
- 21 programs measured in the first run: all labels correct (table in `hand_check_1207.md`; their counts are identical in the corrected counter).
- 9 programs that the first run had not measured (#1, 3, 5, 7, 10, 14, 20, 21, 24), inspected with the corrected counter: all labels correct.
  #1 jacobi2d, #3 gesummv, #14 and #21 heat3d, #20 2mm, #24 syrk (all Haiku 4.5): scalar loops with `imul` index arithmetic and `mulsd/addsd`, share 0.00. #5 dot Haiku 4.5: `movupd`/`mulpd` on XMM, share 1.00, width 128 (SSE2, 2 lanes).
  #7 bicg MiMo, #10 jacobi2d Nemotron: `vmulpd/vaddpd` on YMM, share 1.00.

Disagreements between the static and dynamic label on sort8, histogram and jacobi2d, listed after the fix: sort8 0, jacobi2d 0, histogram 14 (static vectorised, dynamic scalar). All 14 are hand-checked:
- #30-42 (Claude Opus 5 with and without thinking, L0-L3; 13 programs): 4x or 8x unrolled scalar `incq (%reg,%idx,8)` scatter increments, 8.4 million executions per instruction; the packed `vpaddq` sits in a combine step and runs 64 times (#30 and #33 checked instruction by instruction; the other 11 have share 0.00 and scalar loads/`incq` or `cmp` in the profile). Dynamic label correct.
- #43 (GLM-5.3-Flash, L2): a 39-instruction AVX2 path (`vpcmpeqq`/`vpsubq`) that never executes at this input; the hot loop is scalar `mov`/`cmp`. Dynamic label correct.
Over all strict-correct programs the labels disagree on 236 of 8,121 (2.9%), always static vectorised and dynamic scalar (spmv 65, mvt 37, gemver 34, prefix_sum 27, atax 24, bicg 15, histogram 14, syrk 7, ...). The prompt asked for the same check on one stencil; jacobi2d has no disagreement left.

## 3. Large against small size (`work/counts_small_range.jsonl`)

200 programs drawn with `random.Random(20261204)` from the 8,200 distinct programs, counted at the small size and compared with the large size: the label is the same for 200 of 200; largest share difference 0.29 (`heat3d:f4b3ce9b3108e05b`). No program in the sample changes label between the two sizes.

## 4. Counting error found and fixed

See README, "Changes after the first run". 1,533 distinct programs (1,552 cells) had no count in the first run because `--toggle-collect=<function>` needs an `STT_FUNC` symbol with a size.
They were recounted with the whole process collected and the instructions filtered to the answer's text sections (`--collect range`). Control: 300 programs counted correctly in the first run
(random, seed 20261204) were counted again in the new mode: packed and scalar counts identical for 300 of 300. A count with no instruction inside the answer's text is now an error (`no_count`), and `simd_report.py` stops if a passing program has none.

## 5. Programs without a dynamic label

18 of the 8,205 passing programs have no count: 7 crash (SIGSEGV) and 11 fail the correctness check at the large size. These are the 7 crashes and 11 wrong results of the benchmark-size check in the paper;
none is strict-correct, so no rate in `rates.md` depends on them. One strict-correct `lower_bound` program (Qwen3.8-27B reasoning low, L1, repeat 0) takes about 1,000 s per call natively at the large size; it was counted at the small size
(scalar, share 0.00) and is the only program whose label does not come from the large size.

## 6. Limits

- The counts are from the harness's `check` mode: one call of the function on the benchmark input through its ABI trampoline, not the repeated timed calls.
- Valgrind does not run AVX-512. No run ended in SIGILL (the 7 failed runs are SIGSEGV of programs the benchmark-size check already lists as crashing).
- The integer-kernel rule for loop control is a heuristic over at most 8 preceding instructions; in the hand checks of histogram (14), prefix_sum (1) and popcount (1) the only miscounted instruction was the pointer `add $0x40` of a SWAR loop, which does not change a label.
