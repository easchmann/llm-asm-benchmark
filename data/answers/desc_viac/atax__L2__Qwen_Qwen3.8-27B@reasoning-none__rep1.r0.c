void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* First compute tmp = A * x
     * tmp[i] = sum_j A[i*n + j] * x[j]  for i in [0, m)
     */
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Then compute y = A^T * tmp
     * y[j] = sum_i A[i*n + j] * tmp[i]  for j in [0, n)
     */
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
