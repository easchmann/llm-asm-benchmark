/* axpy.c -- y[i] = a * x[i] + y[i] for i in [0, n) */

void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are guaranteed not to overlap, so restrict-qualified
       copies are valid and let GCC vectorize the loop without
       emitting run-time aliasing checks. */
    const double *restrict xr = x;
    double *restrict yr = y;

    long i = 0;

    /* Unroll by 4; the epilogue handles the remainder. */
    for (; i + 4 <= n; i += 4) {
        yr[i + 0] = a * xr[i + 0] + yr[i + 0];
        yr[i + 1] = a * xr[i + 1] + yr[i + 1];
        yr[i + 2] = a * xr[i + 2] + yr[i + 2];
        yr[i + 3] = a * xr[i + 3] + yr[i + 3];
    }
    for (; i < n; i++)
        yr[i] = a * xr[i] + yr[i];
}
