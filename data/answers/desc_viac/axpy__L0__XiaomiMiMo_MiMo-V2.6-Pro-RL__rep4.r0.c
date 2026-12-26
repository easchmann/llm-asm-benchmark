/*
 * axpy:  y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * Plain C11.  No inline assembly and no SIMD intrinsics: the body is written
 * so that GCC's auto-vectoriser can pack it into SSE/AVX/AVX-512 code.
 *
 *  - the pointers are re-bound to `restrict` names, which is valid because
 *    x and y do not overlap -> no run-time alias checks / peeling needed;
 *  - four independent elements per pass give the vectoriser a clean body and
 *    keep the load/store ports busy;
 *  - the scalar tail handles whatever is left over (n >= 1, no size assumed).
 */

void axpy(long n, double a, const double *x, double *y)
{
    const double * restrict xp = x;
    double * const restrict yp = y;

    const long lim = n & ~3L;   /* largest multiple of 4 that is <= n */
    long i = 0L;

    /* Main part: 4 elements per iteration. */
#pragma GCC ivdep
    for (; i < lim; i += 4L) {
        yp[i]     = a * xp[i]     + yp[i];
        yp[i + 1] = a * xp[i + 1] + yp[i + 1];
        yp[i + 2] = a * xp[i + 2] + yp[i + 2];
        yp[i + 3] = a * xp[i + 3] + yp[i + 3];
    }

    /* Remaining 0..3 elements. */
#pragma GCC ivdep
    for (; i < n; i += 1L) {
        yp[i] = a * xp[i] + yp[i];
    }
}
