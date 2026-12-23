void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Zero out y */
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* For each row i of A, compute tmp[i] = sum_j A[i][j] * x[j] */
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }

    /* For each row i of A, for each column j of A, y[j] += A[i][j] * tmp[i] */
    for (long i = 0; i < m; i++) {
        double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * t;
        }
    }
}
