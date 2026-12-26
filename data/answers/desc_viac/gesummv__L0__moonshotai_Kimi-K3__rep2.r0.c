void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    /* The caller guarantees none of the arrays overlap, so expose that
       fact to the compiler via restrict-qualified local pointers. */
    const double *restrict Ar = A;
    const double *restrict Br = B;
    const double *restrict xr = x;
    double *restrict tmpr = tmp;
    double *restrict yr = y;

    for (long i = 0; i < n; i++) {
        const double *restrict arow = Ar + i * n;
        const double *restrict brow = Br + i * n;
        double t = 0.0;
        double s = 0.0;

        for (long j = 0; j < n; j++) {
            t = arow[j] * xr[j] + t;
            s = brow[j] * xr[j] + s;
        }

        tmpr[i] = t;
        yr[i] = alpha * t + beta * s;
    }
}
