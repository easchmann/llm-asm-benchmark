/*
 * scal: in-place scaling of a vector.
 *
 *   x[i] <- a * x[i]   for i = 0, ..., n-1
 *
 * x has n elements and is updated in place. n >= 1.
 */

void scal(long n, double a, double *x)
{
    double *restrict xr = x; /* helps the compiler vectorize the loop */

    for (long i = 0; i < n; ++i)
        xr[i] = a * xr[i];
}
