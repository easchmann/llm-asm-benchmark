void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * A is m x m unit lower triangular (diagonal = 1, only strictly lower part stored)
     * A is stored row-major: A(i,j) is at A[i*m + j]
     * B is m x n, stored row-major: B(i,j) is at B[i*n + j]
     *
     * A^T is upper triangular. (A^T B)(i,j) = sum over k of A^T(i,k) * B(k,j)
     * A^T(i,k) = A(k,i)
     * Since A is unit lower triangular, A(k,i) is:
     *   - 1 if k == i
     *   - stored value if k > i (strictly lower part)
     *   - 0 if k < i (upper part, not used)
     *
     * So (A^T B)(i,j) = sum_{k=i}^{m-1} A(k,i) * B(k,j)
     * where A(i,i) = 1, and A(k,i) for k > i are the stored values.
     *
     * The problem is that we must NOT read A(k,i) for k < i (those are arbitrary/ignored),
     * and we must treat A(i,i) as 1.0 regardless of what's stored there.
     *
     * So: result(i,j) = alpha * (sum_{k=i+1}^{m-1} A(k,i) * B(k,j) + 1.0 * B(i,j))
     *                       = alpha * (B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j))
     */
    long i, j, k;
    
    for (i = 0; i < m; i++) {
        for (j = 0; j < n; j++) {
            double sum = B[i * n + j]; /* A(i,i) = 1.0 */
            for (k = i + 1; k < m; k++) {
                /* A(k,i) is the stored value at A[k*m + i] */
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
