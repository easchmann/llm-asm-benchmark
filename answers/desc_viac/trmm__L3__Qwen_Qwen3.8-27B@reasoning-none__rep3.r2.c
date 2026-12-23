void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * where A is m x m unit lower triangular, B is m x n.
     *
     * A is unit lower triangular: A[i][i] = 1, A[r][c] nonzero when r >= c.
     * Element (r, c) of A is at index r*m + c.
     *
     * A^T is upper triangular: (A^T)[i][j] = A[j][i], nonzero when j <= i.
     *
     * C = A^T * B:
     *   C[i][j] = sum_{k=0}^{m-1} (A^T)[i][k] * B[k][j]
     *           = sum_{k=0}^{m-1} A[k][i] * B[k][j]
     *
     * Since A[k][i] is nonzero only when k >= i:
     *   C[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
     *
     * B_new[i][j] = alpha * C[i][j]
     *
     * We process rows in reverse order so that when computing row i,
     * rows k > i have not yet been overwritten.
     */
    for (long i = m - 1; i >= 0; i--) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j]; /* diagonal contribution: A[i][i] = 1 */
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
