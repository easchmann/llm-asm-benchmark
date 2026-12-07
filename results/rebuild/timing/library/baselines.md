# Library baselines over gcc -O2, new session (small / large); paper and main timings: FFTW 6.23 / 6.24, cholesky 3.72 / 14.96, lu 2.62 / 8.67

fft fftw 6.47 / 6.34 ; gcc -O2 ms 0.07502 / 94.98
cholesky openblas 3.72 / 14.99 ; gcc -O2 ms 0.0957 / 154.6
lu openblas 2.61 / 8.68 ; gcc -O2 ms 0.1648 / 184.3
