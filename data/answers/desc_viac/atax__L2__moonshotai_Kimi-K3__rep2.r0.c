void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    for (j = 0; j < n; j++)
        y[j] = 0.0;

    for (i = 0; i < m; i++) {
        const double *row = A + i * n;
        double t = 0.0;

        for (j = 0; j < n; j++)
            t += row[j] * x[j];

        tmp[i] = t;

        for (j = 0; j < n; j++)
            y[j] += row[j] * t;
    }
}
