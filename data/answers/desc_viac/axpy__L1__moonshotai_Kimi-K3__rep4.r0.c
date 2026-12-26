/*
 * axpy: y <- a * x + y
 *
 * n  : number of elements (>= 1)
 * a  : scalar multiplier
 * x  : input array of n doubles
 * y  : input/output array of n doubles (does not overlap with x)
 */
void axpy(long n, double a, const double *x, double *y)
{
    /* "restrict" lets the compiler exploit the guaranteed
       non-overlap of x and y for auto-vectorization. */
    const double *restrict xr = x;
    double *restrict yr = y;

    for (long i = 0; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
