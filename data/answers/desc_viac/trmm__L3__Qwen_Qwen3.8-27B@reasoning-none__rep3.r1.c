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
     * Since B is overwritten in place, we need to be careful. Using a
     * temporary buffer is the cleanest approach.
     */
    
    // Allocate temporary buffer for the result
    double *temp = (double *)malloc((size_t)m * (size_t)n * sizeof(double));
    if (!temp) return;
    
    // Compute C = A^T * B into temp
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = B[(size_t)i * (size_t)n + (size_t)j]; // diagonal contribution: A[i][i] = 1
            for (long k = i + 1; k < m; k++) {
                sum += A[(size_t)k * (size_t)m + (size_t)i] * B[(size_t)k * (size_t)n + (size_t)j];
            }
            temp[(size_t)i * (size_t)n + (size_t)j] = alpha * sum;
        }
    }
    
    // Copy back to B
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            B[(size_t)i * (size_t)n + (size_t)j] = temp[(size_t)i * (size_t)n + (size_t)j];
        }
    }
    
    free(temp);
}
