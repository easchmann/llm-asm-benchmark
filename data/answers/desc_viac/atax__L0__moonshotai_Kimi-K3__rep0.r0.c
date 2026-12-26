void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    for (long i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double t = 0.0;
        for (long j = 0; j < n; j++)
            t += Ai[j] * x[j];
        tmp[i] = t;
        for (long j = 0; j < n; j++)
            y[j] += Ai[j] * t;
    }
}
