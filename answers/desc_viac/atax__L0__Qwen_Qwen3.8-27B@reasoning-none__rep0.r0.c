void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* First compute tmp = A * x (matrix-vector product) */
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Now compute y = A^T * tmp (transposed matrix-vector product) */
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
