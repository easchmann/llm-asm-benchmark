void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are guaranteed not to overlap; telling the compiler via
       restrict lets it safely reorder/vectorize the loop. */
    const double *restrict xr = x;
    double *restrict yr = y;

    for (long i = 0; i < n; ++i) {
        yr[i] += a * xr[i];
    }
}
