void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    const double *row = A;
    for (long i = 0; i < m; ++i, row += n) {
        double sum = 0.0;

        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }

        tmp[i] = sum;

        for (long j = 0; j < n; ++j) {
            y[j] += row[j] * sum;
        }
    }
}
