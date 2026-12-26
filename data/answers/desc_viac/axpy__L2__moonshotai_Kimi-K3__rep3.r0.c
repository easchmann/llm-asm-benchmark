void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are guaranteed not to overlap, so restrict-qualified
       copies let the compiler vectorize safely. */
    const double *restrict xr = x;
    double *restrict yr = y;

    long i = 0;

    /* Unroll by 4 to reduce loop overhead. */
    for (; i + 4 <= n; i += 4) {
        yr[i]     = a * xr[i]     + yr[i];
        yr[i + 1] = a * xr[i + 1] + yr[i + 1];
        yr[i + 2] = a * xr[i + 2] + yr[i + 2];
        yr[i + 3] = a * xr[i + 3] + yr[i + 3];
    }

    /* Handle the remainder. */
    for (; i < n; ++i)
        yr[i] = a * xr[i] + yr[i];
}
