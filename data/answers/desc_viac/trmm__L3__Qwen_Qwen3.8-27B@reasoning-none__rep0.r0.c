#include <stddef.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * where A is m x m unit lower triangular (diagonal = 1, only entries
     * below diagonal used), stored row-major.
     * B is m x n, stored row-major.
     *
     * A^T is upper triangular: (A^T)[i][j] = A[j][i] for j >= i, else 0.
     * Wait, let me think more carefully.
     *
     * A is lower triangular: A[k][i] is nonzero for k >= i (row k, col i).
     * The diagonal A[i][i] = 1.
     * Entries above the diagonal (k < i) are ignored.
     *
     * A^T is the transpose: (A^T)[i][j] = A[j][i].
     * So (A^T)[i][j] = A[j][i]. For this to be nonzero, we need j >= i in A's
     * indexing... wait, let me re-examine.
     *
     * A is lower triangular: A[row][col] is nonzero when row >= col.
     * So A[j][i] is nonzero when j >= i.
     *
     * (A^T)[i][j] = A[j][i], which is nonzero when j >= i.
     * So A^T is upper triangular: (A^T)[i][j] is nonzero when i <= j.
     *
     * We compute C = A^T * B, where C is m x n.
     * C[i][j] = sum over k of (A^T)[i][k] * B[k][j]
     *         = sum over k of A[k][i] * B[k][j]
     *
     * Now, A[k][i] is nonzero only when k >= i (since A is lower triangular).
     * So the sum is over k from i to m-1.
     *
     * C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     *
     * Note that A[i][i] = 1, so the k=i term is 1 * B[i][j] = B[i][j].
     * For k > i, A[k][i] is the actual stored value.
     *
     * So B_new[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
     *
     * We can compute this in-place if we go from i = m-1 down to 0, because
     * when computing row i, we need B[k][j] for k > i, which haven't been
     * modified yet (since we go bottom to top). Wait, actually we're overwriting
     * B, so if we compute row i and overwrite B[i][j], then when computing row
     * i-1, we need B[k][j] for k >= i-1, which includes row i. But row i has
     * been overwritten. So we need to be careful.
     *
     * Let me reconsider. C[i][j] depends on B[k][j] for k >= i. If we compute
     * from i = m-1 down to 0, then when computing C[i][j], we need B[k][j] for
     * k from i to m-1. The rows k > i have not been overwritten yet (since we're
     * going bottom to top), so they still contain the original B values. Row i
     * itself: we're about to overwrite it, but we read B[i][j] first (the k=i
     * term is just B[i][j] since A[i][i]=1). So we can read B[i][j] before
     * writing.
     *
     * So the algorithm is:
     * For i from m-1 down to 0:
     *   For j from 0 to n-1:
     *     sum = B[i][j]  (since A[i][i] = 1)
     *     For k from i+1 to m-1:
     *       sum += A[k*m + i] * B[k*n + j]
     *     B[i*n + j] = alpha * sum
     *
     * This should work because when we process row i, rows i+1, ..., m-1 have
     * not been modified yet (we process bottom to top), so B[k*n+j] for k > i
     * still holds the original values.
     */
    for (long i = m - 1; i >= 0; i--) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j]; /* A[i][i] = 1 */
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
