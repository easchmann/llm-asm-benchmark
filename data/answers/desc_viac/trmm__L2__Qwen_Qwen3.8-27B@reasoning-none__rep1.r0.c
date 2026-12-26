void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * A is m x m unit lower triangular (diagonal = 1, only strictly lower part stored)
     * A is stored row-major: A(i,j) is at A[i*m + j]
     * B is m x n, stored row-major: B(i,j) is at B[i*n + j]
     *
     * A^T is upper triangular. (A^T B)(i,j) = sum over k of A^T(i,k) * B(k,j)
     * A^T(i,k) = A(k,i) for k >= i (since A is lower triangular, A(k,i) is non-zero only when k >= i)
     * Actually, A is unit lower triangular, so A(k,i) is non-zero only when k >= i.
     * A^T(i,k) = A(k,i). For A^T to be non-zero, we need A(k,i) != 0, which means k >= i.
     * So (A^T B)(i,j) = sum_{k=i}^{m-1} A(k,i) * B(k,j)
     *
     * Note: A(i,i) = 1 (unit diagonal). A(k,i) for k > i is stored. A(k,i) for k < i is 0 (upper part).
     *
     * So for row i of the result:
     *   result(i,j) = alpha * sum_{k=i}^{m-1} A(k,i) * B(k,j)
     */
    long i, j, k;
    
    for (i = 0; i < m; i++) {
        for (j = 0; j < n; j++) {
            double sum = 0.0;
            for (k = i; k < m; k++) {
                /* A(k,i) = A[k*m + i] */
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
