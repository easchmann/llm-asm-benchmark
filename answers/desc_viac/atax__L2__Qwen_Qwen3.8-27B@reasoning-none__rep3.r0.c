void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Step 1: compute tmp = A * x
       tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
       for i = 0, ..., m-1
    */
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += A_row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Step 2: compute y = A^T * tmp
       y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
       for j = 0, ..., n-1
    */
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
