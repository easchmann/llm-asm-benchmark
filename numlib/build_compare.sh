#!/bin/sh
# builds numlib/build/compare (numlib/compare.c with the four ref.c ports, FFTW double and quad, OpenBLAS) and
# writes numlib/build/compare.md
set -e
cd "$(dirname "$0")"
mkdir -p build
D=../kernels/desc
gcc -O2 compare.c $D/fft/ref.c $D/cholesky/ref.c $D/lu/ref.c $D/cg/ref.c -o build/compare \
    -l:libfftw3q.so.3 -l:libfftw3.so.3 -l:libopenblas.so.0 -lquadmath -lm
taskset -c 0-15 build/compare > build/compare.md
