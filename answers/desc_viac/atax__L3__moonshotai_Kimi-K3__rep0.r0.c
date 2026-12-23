void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double *restrict a = A;
    const double *restrict xv = x;
    double *restrict yv = y;
    double *restrict tv = tmp;

    for (long i = 0; i < m; ++i) {
        const double *row = a + i * n;
        double sum = 0.0;

        for (long j = 0; j < n; ++j)
            sum += row[j] * xv[j];

        tv[i] = sum;
    }

    for (long j = 0; j < n; ++j)
        yv[j] = 0.0;

    for (long i = 0; i < m; ++i) {
        const double *row = a + i * n;
        const double t = tv[i];

        for (long j = 0; j < n; ++j)
            yv[j] += row[j] * t;
    }
}
