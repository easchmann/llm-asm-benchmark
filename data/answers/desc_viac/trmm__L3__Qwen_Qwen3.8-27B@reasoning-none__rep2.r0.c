void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute: B = alpha * (A^T * B)
     *
     * A is m x m, unit lower triangular (stored row-major).
     * B is m x n (stored row-major).
     *
     * A^T is unit upper triangular.
     *
     * Let C = A^T * B.
     * C(i, j) = sum_k A^T(i, k) * B(k, j) = sum_k A(k, i) * B(k, j)
     *
     * Since A is unit lower triangular, A(k, i) is nonzero only when k >= i
     * (because A(k,i) is below or on the diagonal when k >= i).
     * For k < i, A(k, i) is above the diagonal, which is 0 (unit lower triangular means
     * strictly upper part is 0, diagonal is 1, lower part has values).
     *
     * Wait, let me re-read the problem statement carefully.
     *
     * "A is unit lower triangular: its diagonal is taken to be 1 and only the entries 
     * below the diagonal (k > i for element (k, i)) are used; all other entries of A 
     * hold arbitrary values and must be ignored."
     *
     * So for element (k, i): if k > i, it's below diagonal and used. If k == i, diagonal = 1.
     * If k < i, it's above diagonal and ignored (treated as 0).
     *
     * So A(k, i) is nonzero only for k >= i.
     *
     * C(i, j) = sum_{k=i}^{m-1} A(k, i) * B(k, j)
     * where A(i, i) = 1.
     *
     * So:
     * C(i, j) = B(i, j) + sum_{k=i+1}^{m-1} A(k, i) * B(k, j)
     *
     * Then B(i, j) = alpha * C(i, j)
     */
    
    long i, j, k;
    
    for (i = 0; i < m; i++) {
        for (j = 0; j < n; j++) {
            double sum = 0.0;
            for (k = i; k < m; k++) {
                double a_val;
                if (k == i) {
                    a_val = 1.0;
                } else {
                    /* A(k, i) is stored at row k, column i, which is index k*m + i */
                    a_val = A[k * m + i];
                }
                /* B(k, j) is stored at row k, column j, which is index k*n + j */
                sum += a_val * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
