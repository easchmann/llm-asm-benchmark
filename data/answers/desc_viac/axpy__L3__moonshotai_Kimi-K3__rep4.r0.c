void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are documented to be non-overlapping; restrict-qualify
       local copies so the compiler can safely reorder/vectorize. */
    const double *restrict xr = x;
    double *restrict yr = y;

    for (long i = 0; i < n; i++)
        yr[i] += a * xr[i];
}
