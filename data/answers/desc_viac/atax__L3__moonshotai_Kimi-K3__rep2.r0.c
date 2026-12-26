void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    for (long i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double s = 0.0;
        for (long j = 0; j < n; j++)
            s += Ai[j] * x[j];
        tmp[i] = s;
    }

    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    for (long i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double t = tmp[i];
        for (long j = 0; j < n; j++)
            y[j] += Ai[j] * t;
    }
}
