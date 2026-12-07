# Library-grade baselines, new session

perf_run.py --libraries --kernels fft cholesky lu --out perf (2026-12-04 ~14:1x JST, core 20, kernel 6.12.0-264.21.1.el10_3, gcc 14.4.1-5),
under the timing lock. `baselines.md`: speed over gcc -O2 of the same session, small / large:
FFTW 6.47 / 6.34 (main timings and paper 6.23 / 6.24: +3.7% / +1.6%), cholesky OpenBLAS LAPACK 3.72 / 14.99 (3.72 / 14.96),
lu 2.61 / 8.68 (2.62 / 8.67). Main timings recomputed from results/perf_lib give exactly the paper's numbers.
