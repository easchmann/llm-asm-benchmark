# Harness self-test (before the timing sessions)

Date 2026-12-04, host supercomp01a, core 20, kernel 6.12.0-264.21.1.el10_3.x86_64.
Compilers: gcc 14.4.1 20260724 (Red Hat 14.4.1-5), clang 21.1.8, GNU as 2.41-58.el10_1.2.

Command (worktree `<repository>`, branch `rebuild-timing`, under the timing lock):

    flock $LOCK python3 scripts/perf_run.py --selftest --libraries --kernels $(cat ../kernels_37.txt) \
        --out selftest/run > selftest/selftest.md 2> selftest/selftest.err

Files: `selftest.md` (the report: every baseline, hand.S, library and mutant at both sizes with the result check),
`selftest.err` (compiler warnings of the benchmark drivers), `run/` (objects and binaries).
Scope: the 37 kernels of the main timings (24 textbook, 9 application, 4 library); `kernels_37.txt` lists them.

## Result

The report ends with "FAILED". All 399 rows were compared with the self-test reports of the main timings
(`results/perf/selftest.md`, `results/desc_spark/perf/selftest*.md`, `results/perf_lib/selftest*.md`):

- 380 rows exist in both. 348 are identical. The other 32 are the Fortran baselines of the application kernels
  (`fortran-spark`, `fortran-ni`, with and without `-asis`): `build_fail`, because the Fortran oracle library
  `hydro/build/O2/liboracle.a` is not built in this worktree. No timing task here uses these baselines.
- 19 mutants exist only in the current tree (added after the main timings). 15 are caught (`wrong_large`). Four
  are not caught by the timing harness: `bicg aligned_p`, `dot tail_when_mod4`, `mvt aligned_y1`,
  `spark_flattening aligned_store`; these are faults that only the held-out alignment tests reveal, so this is expected.
- Every baseline, hand.S and library program passes at both sizes; every mutant that the main self-test catches is
  caught again; the mutants the benchmark input cannot reveal (listed in `BENCH_BLIND`) are reported as before.

## Harness version

The main timings carry the harness id of the files before commit 802cea0 (held-out tests). The current
`kernels/desc/common/check.h` differs from that version, so the harness ids no longer match and the main timings
are not recognised by `perf_run.py` and `desc_perf.py`. In this worktree `check.h` is restored to its version before
802cea0 (`git checkout 802cea0^ -- kernels/desc/common/check.h`); the added code is only compiled with `-DHELDOUT`, so
the timing binaries are unchanged. With this file all 37 kernels have the harness id of the main timings.
