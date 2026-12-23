void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j, k;

    /* First compute tmp = A * x, where tmp has length m */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Then compute y = A^T * tmp, where y has length n */
    for (j = 0; j < n; j++) {
        double sum = 0.0;
        for (i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
