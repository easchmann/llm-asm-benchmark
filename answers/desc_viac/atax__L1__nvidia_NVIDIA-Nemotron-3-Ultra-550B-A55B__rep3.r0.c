void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        double sum = 0.0;
        for (j = 0; j < n; ++j) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;

        for (j = 0; j < n; ++j) {
            y[j] += A[i * n + j] * tmp[i];
        }
    }
}
