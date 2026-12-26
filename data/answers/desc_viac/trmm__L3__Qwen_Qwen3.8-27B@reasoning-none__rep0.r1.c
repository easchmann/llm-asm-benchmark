#include <stddef.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * where A is m x m unit lower triangular (diagonal = 1, only entries
     * below diagonal used), stored row-major.
     * B is m x n, stored row-major.
     *
     * A is lower triangular: A[row][col] is nonzero when row >= col.
     * Diagonal entries A[i][i] = 1.
     *
     * A^T is upper triangular: (A^T)[i][j] = A[j][i], nonzero when i <= j.
     *
     * We compute C = A^T * B, where C is m x n.
     * C[i][j] = sum over k of (A^T)[i][k] * B[k][j]
     *         = sum over k of A[k][i] * B[k][j]
     *
     * A[k][i] is nonzero only when k >= i (since A is lower triangular).
     * So the sum is over k from i to m-1.
     *
     * C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     *
     * We need to compute this in-place on B. The issue is that C[i][j] depends
     * on the original B[k][j] for k from i to m-1.
     *
     * If we compute from i=0 up to m-1 (top to bottom), then when computing
     * row i, rows 0..i-1 have been overwritten. But C[i][j] only depends on
     * B[k][j] for k >= i, so the already-overwritten rows (k < i) are not
     * needed. The rows k >= i still hold original values. So top-to-bottom
     * should work!
     *
     * Wait, let me re-examine. If we go top to bottom:
     * - When computing C[i][j], we need B_orig[k][j] for k from i to m-1.
     * - Rows 0 to i-1 have been overwritten with C[0..i-1][j].
     * - Rows i to m-1 still hold original B values.
     * - So we can correctly compute C[i][j] using the current B values for k >= i.
     *
     * This should work. Let me verify with a small example.
     *
     * m=2, n=1, A = [[1, 0], [a, 1]], B = [[x], [y]]
     * A^T = [[1, a], [0, 1]]
     * C = A^T * B = [[x + a*y], [y]]
     * B_new = alpha * C
     *
     * Top to bottom:
     * i=0: C[0][0] = A[0][0]*B[0][0] + A[1][0]*B[1][0] = 1*x + a*y = x + a*y
     *       B[0][0] = alpha * (x + a*y)
     * i=1: C[1][0] = A[1][1]*B[1][0] = 1*y = y
     *       B[1][0] = alpha * y
     * Correct!
     *
     * Now let's check the bottom-to-top approach:
     * i=1: C[1][0] = A[1][1]*B[1][0] = y
     *       B[1][0] = alpha * y
     * i=0: C[0][0] = A[0][0]*B[0][0] + A[1][0]*B[1][0]
     *       But B[1][0] is now alpha*y, not y!
     *       C[0][0] = x + a*(alpha*y) = x + a*alpha*y  -- WRONG
     *
     * So bottom-to-top is wrong. Top-to-bottom is correct.
     */
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j]; /* A[i][i] = 1, so term k=i is 1 * B[i][j] */
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
