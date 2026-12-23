void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * where A is m x m unit lower triangular, B is m x n.
     * A is unit lower triangular: A[i][i] = 1, A[i][j] = 0 for i > j.
     * Wait, let me re-read: "its diagonal is taken to be 1 and only the entries below the diagonal (k > i for element (k, i)) are used"
     * So A[k][i] is nonzero when k > i (row index k > column index i). This means A is lower triangular with the convention that
     * element at row r, column c is A[r][c], and it's nonzero when r > c (strictly lower triangular) plus diagonal = 1.
     * 
     * So A[r][c] is nonzero when r >= c, with A[r][r] = 1.
     * 
     * A^T is upper triangular: (A^T)[i][j] = A[j][i], which is nonzero when j <= i (i.e., row <= col in A^T).
     * 
     * We want C = A^T * B, then B = alpha * C.
     * C[i][j] = sum_{k=0}^{m-1} (A^T)[i][k] * B[k][j] = sum_{k=0}^{m-1} A[k][i] * B[k][j]
     * 
     * Since A[k][i] is nonzero only when k >= i (k > i for strictly lower, or k == i for diagonal=1):
     * C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     * 
     * Where A[k][i] = 1 if k == i, else A[k][i] is the stored value.
     * 
     * So: C[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
     * 
     * Then B[i][j] = alpha * C[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     * 
     * Important: we're overwriting B in place. Since C[i][j] depends on B[k][j] for k > i, we need to be careful.
     * If we process i from bottom to top (i = m-1 down to 0), then when computing row i, the rows k > i have already been
     * overwritten? Wait, no. Let's think again.
     * 
     * B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j])
     * 
     * If we process i from m-1 down to 0, then when computing B_new[i][j], we need B_old[k][j] for k > i.
     * But B_old[k][j] for k > i... if we've already overwritten row k > i, then B[k][j] is now B_new[k][j], not B_old[k][j].
     * 
     * So we cannot directly overwrite in-place if we go top to bottom or bottom to top naively.
     * 
     * Wait, let me reconsider. B_new[k][j] = alpha * (B_old[k][j] + sum_{t=k+1}^{m-1} A[t][k] * B_old[t][j])
     * 
     * This is a system where each row depends on rows below it. This is like a lower triangular solve but in the transpose sense.
     * 
     * Actually, this is equivalent to: B_new = alpha * A^T * B_old
     * 
     * Since A^T is upper triangular, this is a forward substitution style but for the output.
     * 
     * Let me think differently. We can use a temporary buffer for one row, or we can compute it carefully.
     * 
     * Actually, since B_new[i] depends on B_old[i] and B_old[k] for k > i, if we process i from m-1 down to 0:
     * - When i = m-1: B_new[m-1][j] = alpha * B_old[m-1][j] (no sum, since k > m-1 is empty)
     *   We can write this to B[m-1][j] directly.
     * - When i = m-2: B_new[m-2][j] = alpha * (B_old[m-2][j] + A[m-1][m-2] * B_old[m-1][j])
     *   But B[m-1][j] is now B_new[m-1][j] = alpha * B_old[m-1][j], not B_old[m-1][j].
     *   So we'd need B_old[m-1][j] = B_new[m-1][j] / alpha.
     * 
     * This gets messy. Better to use a temporary buffer.
     * 
     * Alternative: Use a temporary array of size n for intermediate results, processing row by row from bottom to top.
     * 
     * Actually, the cleanest approach: allocate a temporary matrix of size m x n, compute the result there, then copy back.
     * But m and n are runtime arguments, so we'd need to allocate. Let me check if that's acceptable.
     * 
     * Alternatively, we can process row by row from bottom to top, using the fact that we only need the original values of rows below the current one. But since we're overwriting, we lose them.
     * 
     * Let me use a temporary buffer. We'll allocate an array of size m*n doubles.
     * 
     * Actually, wait. Let me reconsider the in-place approach more carefully.
     * 
     * If we go from bottom row to top row:
     * For i = m-1, m-2, ..., 0:
     *   For each column j:
     *     temp = B[i][j]  (this is B_old[i][j])
     *     For k = i+1 to m-1:
     *       temp += A[k][i] * B[k][j]  (but B[k][j] is B_new[k][j] = alpha * B_old_contribution[k][j])
     *     
     * This doesn't work directly because B[k][j] has been scaled by alpha already.
     * 
     * So in-place is tricky. Let me just use a temporary buffer.
     * 
     * Actually, I can avoid a full temporary buffer by noting that I only need to store the original B values for the rows I haven't processed yet. But since I'm processing from bottom to top, when I'm at row i, all rows k > i have been overwritten. 
     * 
     * So let me just allocate a temporary array of size m * n.
     */
    
    // Allocate temporary buffer for the result
    double *temp = (double *)malloc((size_t)m * (size_t)n * sizeof(double));
    if (!temp) return; // In case of allocation failure, just return (though this is bad practice)
    
    // Compute C = A^T * B
    // C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
    // where A[k][i] = 1 if k == i, else A[k][i] is the stored value
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            for (long k = i; k < m; k++) {
                double a_val;
                if (k == i) {
                    a_val = 1.0; // unit diagonal
                } else {
                    // A[k][i], stored at k*m + i
                    a_val = A[(size_t)k * (size_t)m + (size_t)i];
                }
                sum += a_val * B[(size_t)k * (size_t)n + (size_t)j];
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
