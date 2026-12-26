void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* tmp = A * x  (tmp has m elements) */
    for (long i = 0; i < m; i++) {
        const double *row = A + i * n;
        double s = 0.0;
        for (long j = 0; j < n; j++)
            s += row[j] * x[j];
        tmp[i] = s;
    }

    /* y = A^T * tmp  (y has n elements) */
    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    for (long i = 0; i < m; i++) {
        const double *row = A + i * n;
        double t = tmp[i];
        for (long j = 0; j < n; j++)
            y[j] += row[j] * t;
    }
}
