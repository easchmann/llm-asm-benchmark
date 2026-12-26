/*
 * axpy - compute y = a*x + y for vectors of length n (n >= 1).
 *
 * Plain C11, no external headers required.
 * x and y do not overlap, which is expressed with local `restrict`
 * pointers so the compiler may assume they alias nothing.
 */

void axpy(long n, double a, const double *x, double *y)
{
    const double *restrict xr = x;
    double *restrict yr = y;
    long i;

    for (i = 0; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
