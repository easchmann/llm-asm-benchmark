void trmm(long m, long n, double alpha, const double *A, double *B) {
    /* Compute B = alpha * A^T * B
     * A is m x m unit lower triangular, stored row-major.
     * A^T is upper triangular.
     * Element (i,j) of A is at A[i*m + j].
     * A is unit lower triangular: diagonal is 1, only entries below diagonal (k > i for element (k,i)) are used.
     * 
     * A^T has the transpose: (A^T)(i,j) = A(j,i).
     * Since A is lower triangular, A(j,i) is nonzero only when j <= i (i.e., in the upper triangle of A^T including diagonal).
     * The diagonal of A^T is A(i,i) = 1 (unit).
     * Entries above the diagonal of A^T (j > i) are zero since A(j,i) = 0 when j < i (A is lower triangular).
     * Wait, let me reconsider.
     *
     * A is lower triangular: A(k,i) = 0 for k < i. Nonzero for k >= i.
     * A(i,i) = 1 (unit).
     * A(k,i) for k > i are the stored lower triangular entries.
     *
     * A^T(i,j) = A(j,i).
     * So A^T(i,j) is nonzero when j >= i (since A(j,i) is nonzero when j >= i).
     * A^T(i,i) = A(i,i) = 1.
     * A^T(i,j) for i < j: A(j,i) where j > i, this is a lower triangular entry of A, which is stored/used.
     * A^T(i,j) for i > j: A(j,i) where j < i, this is an upper triangular entry of A, which is zero/ignored.
     *
     * So A^T is upper triangular: A^T(i,j) = 0 for i > j, and A^T(i,j) = A(j,i) for i <= j.
     * Diagonal: A^T(i,i) = 1.
     *
     * (A^T * B)(i, n_col) = sum over j of A^T(i,j) * B(j, n_col)
     * = sum_{j=i}^{m-1} A^T(i,j) * B(j, n_col)   (since A^T(i,j)=0 for j < i)
     * = sum_{j=i}^{m-1} A(j,i) * B(j, n_col)
     * Note: A^T(i,i) = 1, so the j=i term is just B(i, n_col).
     * For j > i, A(j,i) is the stored lower triangular entry.
     *
     * Wait, I need to be careful. Let me re-examine.
     * A^T(i,j) = A(j,i).
     * For the sum (A^T * B)(i, col) = sum_j A^T(i,j) * B(j, col):
     * A^T(i,j) is nonzero only when j >= i (since A^T is upper triangular).
     * So sum_{j=i}^{m-1} A(j,i) * B(j, col).
     * When j = i: A(i,i) = 1, so contribution is B(i, col).
     * When j > i: A(j,i) is the stored value at row j, column i of A.
     *
     * So (A^T * B)(i, col) = B(i, col) + sum_{j=i+1}^{m-1} A[j*m + i] * B(j, col).
     *
     * Then multiply by alpha: B_new(i, col) = alpha * (B(i, col) + sum_{j=i+1}^{m-1} A[j*m + i] * B(j, col)).
     *
     * But we're overwriting B in place. We need to be careful about the order.
     * Since we're computing (A^T * B), and A^T is upper triangular, when computing row i of the result,
     * we depend on rows i, i+1, ..., m-1 of the original B.
     * If we process rows from bottom to top (i = m-1 down to 0), then when we compute row i,
     * rows i+1 through m-1 have already been overwritten with their new values, but we need the OLD values of B for those rows.
     *
     * Alternatively, process from top to bottom: row 0 depends on rows 0,1,...,m-1 of old B.
     * If we compute row 0 first, we still have all old B values. Then compute row 1, which depends on rows 1,...,m-1 of old B. But row 0 has been overwritten, but row 1's computation doesn't depend on row 0. So that's fine.
     * 
     * Wait: (A^T * B)(i, col) depends on B(j, col) for j >= i. So row i of the result depends on rows i, i+1, ..., m-1 of the input B.
     * If we compute rows in order i = 0, 1, 2, ..., m-1, then when computing row i, we need the original values of B(j, col) for j = i, i+1, ..., m-1. Rows 0 to i-1 have already been overwritten, but they are not needed for computing row i. Rows i to m-1 still hold their original values. So we can compute in order i = 0 to m-1, as long as for each row i, we use the current (not yet overwritten) values of B(j, col) for j >= i.
     *
     * But wait, when we overwrite B(i, col), we are changing B at row i. When we later compute row i+1, we need B(j, col) for j >= i+1, which does not include row i. So overwriting row i doesn't affect the computation of row i+1. This works!
     *
     * Actually, let me double-check. For row i, we need B(j, col) for j from i to m-1. At the time we compute row i, rows 0 to i-1 have been overwritten. Rows i to m-1 have NOT been overwritten yet (since we're going in increasing order). So B(j, col) for j >= i are still the original values. 
     *
     * So the algorithm is:
     * for i = 0 to m-1:
     *   for col = 0 to n-1:
     *     sum = B(i, col)  // since A(i,i) = 1
     *     for j = i+1 to m-1:
     *       sum += A(j*m + i) * B(j, col)
     *     B(i, col) = alpha * sum
     *
     * But this is O(m^2 * n) which should be fine.
     *
     * Let me code this up.
     */
    for (long i = 0; i < m; i++) {
        for (long col = 0; col < n; col++) {
            double sum = B[i * n + col];  // diagonal term: A(i,i)=1
            for (long j = i + 1; j < m; j++) {
                sum += A[j * m + i] * B[j * n + col];
            }
            B[i * n + col] = alpha * sum;
        }
    }
}
