/*
 * axpy: y := a * x + y
 *
 * x and y are non-overlapping arrays of n doubles (n >= 1); y is updated in place.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /*
     * The caller guarantees that x and y do not overlap.  Copying the pointers
     * into restrict-qualified locals tells the compiler exactly that, so it is
     * free to vectorize / unroll the loop without run-time alias checks.
     */
    const double * restrict xp = x;
    double * restrict yp = y;
    long i;

    for (i = 0; i < n; ++i) {
        yp[i] = a * xp[i] + yp[i];
    }
}
