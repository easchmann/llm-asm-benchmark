/*
 * axpy: y = a*x + y  (in place), for n elements.
 *
 * Contract: n >= 1, x and y point to n doubles each, y is read/write,
 * and the x and y regions do not overlap.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* Local restrict copies let the compiler assume the two arrays do not
     * overlap (guaranteed by the contract), enabling straightforward
     * vectorization by gcc without any intrinsics. */
    const double * restrict xr = x;
    double * restrict yr = y;

    for (long i = 0; i < n; ++i) {
        yr[i] += a * xr[i];
    }
}
