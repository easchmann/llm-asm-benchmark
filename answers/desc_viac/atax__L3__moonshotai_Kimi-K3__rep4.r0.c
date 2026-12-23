void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* tmp = A * x */
    for (long i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++)
            sum += Ai[j] * x[j];
        tmp[i] = sum;
    }

    /* y = A^T * tmp (accumulated row-wise for unit-stride access to A) */
    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    for (long i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double t = tmp[i];
        for (long j = 0; j < n; j++)
            y[j] += Ai[j] * t;
    }
}
