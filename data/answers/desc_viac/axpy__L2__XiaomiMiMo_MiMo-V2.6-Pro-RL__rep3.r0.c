/*
 * axpy.c
 *
 * BLAS-style  y <- a*x + y  for vectors of length n (n >= 1).
 *
 * x and y are guaranteed not to overlap, so restrict-qualified views of
 * them may be used; this lets the compiler emit fully vectorised code
 * without runtime alias checks.  No intrinsics, no inline assembly, and
 * no external headers are used.
 */

void axpy(long n, double a, const double *x, double *y)
{
    long i;

    if (n <= 0) {
        return;
    }

    /* Contract: x and y never overlap. */
    const double * restrict xr = x;
    double * restrict yr = y;

    /* Main loop, four independent elements per iteration. */
    for (i = 0; i + 4 <= n; i += 4) {
        const double t0 = a * xr[i + 0] + yr[i + 0];
        const double t1 = a * xr[i + 1] + yr[i + 1];
        const double t2 = a * xr[i + 2] + yr[i + 2];
        const double t3 = a * xr[i + 3] + yr[i + 3];

        yr[i + 0] = t0;
        yr[i + 1] = t1;
        yr[i + 2] = t2;
        yr[i + 3] = t3;
    }

    /* Tail: the remaining 0..3 elements. */
    for (; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
