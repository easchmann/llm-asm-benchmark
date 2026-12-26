void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* y = 0 */
    for (j = 0; j < n; j++)
        y[j] = 0.0;

    for (i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double t = 0.0;

        /* tmp[i] = A[i][:] dot x */
        for (j = 0; j < n; j++)
            t += Ai[j] * x[j];
        tmp[i] = t;

        /* y += A[i][:] * tmp[i] */
        for (j = 0; j < n; j++)
            y[j] += Ai[j] * t;
    }
}
