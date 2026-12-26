void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* tmp = A * x */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp */
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < m; i++) {
            sum += A[(long)i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
