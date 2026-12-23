void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Initialize y to zero */
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        /* tmp[i] = A[i] * x */
        for (long j = 0; j < n; ++j) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;

        /* y += A[i]^T * tmp[i] */
        for (long j = 0; j < n; ++j) {
            y[j] += A[i * n + j] * tmp[i];
        }
    }
}
