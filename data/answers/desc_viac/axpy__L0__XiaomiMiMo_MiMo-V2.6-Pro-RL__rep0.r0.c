/*
 * axpy: y <- a*x + y   (double precision, BLAS-style)
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * x and y hold n doubles each, they do not overlap, and y is read and written.
 * Plain C11; no inline assembly, no SIMD intrinsics.
 */

void axpy(long n, double a, const double *x, double *y)
{
    long i;

    /*
     * x and y are guaranteed not to overlap, so every iteration is
     * independent of every other one.  "#pragma GCC ivdep" tells gcc that
     * there are no loop-carried dependences (in particular that the stores to
     * y cannot alias the loads from x), which lets it vectorize and unroll
     * this loop aggressively.  The pragma is ignored by compilers that do not
     * know it, and the code remains valid C11 either way.
     */
#pragma GCC ivdep
    for (i = 0; i < n; i++) {
        y[i] = a * x[i] + y[i];
    }
}
