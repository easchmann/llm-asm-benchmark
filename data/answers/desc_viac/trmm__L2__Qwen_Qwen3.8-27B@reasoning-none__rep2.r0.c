void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* B = alpha * A^T * B
     * A is m x m unit lower triangular (row-major, A[k*m + i] for element (k,i))
     * B is m x n (row-major, B[i*n + j] for element (i,j))
     *
     * (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     *   where A[k][i] is 1 if k==i, and A[k*m + i] if k > i.
     *
     * So result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k*m + i] * B[k][j] )
     */
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            /* Diagonal contribution: A[i][i] = 1, so B[i][j] */
            sum += B[i * n + j];
            /* Lower triangular part: k > i, A[k][i] stored at A[k*m + i] */
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
