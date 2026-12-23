void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;
    for (j = 0; j < n; j++)
        y[j] = 0.0;
    for (i = 0; i < m; i++) {
        double dot = 0.0;
        const double *Ai = A + i * n;
        for (j = 0; j < n; j++)
            dot += Ai[j] * x[j];
        tmp[i] = dot;
        for (j = 0; j < n; j++)
            y[j] += Ai[j] * dot;
    }
}
