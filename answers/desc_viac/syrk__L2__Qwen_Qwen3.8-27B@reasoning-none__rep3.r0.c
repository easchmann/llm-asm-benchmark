void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /*
     * C is n x n, row-major, only lower triangle (j <= i) is updated.
     * A is n x m, row-major.
     * C = alpha * A * A^T + beta * C on the lower triangle.
     *
     * For i >= j:
     *   C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k] + beta * C[i][j]
     */
    
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++) {
            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] = alpha * sum + beta * C[i * n + j];
        }
    }
}
