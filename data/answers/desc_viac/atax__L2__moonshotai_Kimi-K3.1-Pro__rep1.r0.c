void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Compute tmp = A * x. */
    for (long i = 0; i < m; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (long j = 0; j < n; ++j)
            sum += row[j] * x[j];

        tmp[i] = sum;
    }

    /* Compute y = A^T * tmp, accumulating one matrix row at a time. */
    for (long j = 0; j < n; ++j)
        y[j] = 0.0;

    for (long i = 0; i < m; ++i) {
        const double *row = A + i * n;
        const double t = tmp[i];

        for (long j = 0; j < n; ++j)
            y[j] += row[j] * t;
    }
}
