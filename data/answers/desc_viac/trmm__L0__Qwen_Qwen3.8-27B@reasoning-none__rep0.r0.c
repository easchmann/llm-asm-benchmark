#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * (I + A_lower) * B
     * where A_lower is the strictly lower triangular part of A.
     * 
     * For each row i of B, we need to update B[i] based on rows k > i.
     * The update for row i depends on the already-updated values of rows k > i
     * (since we're doing (I + A_lower) * B, and the multiplication is from the left).
     *
     * Wait, let me re-read the reference code:
     * for (long i = 0; i < m; i++)
     *     for (long j = 0; j < n; j++) {
     *         for (long k = i + 1; k < m; k++)
     *             B[i * n + j] += A[k * m + i] * B[k * n + j];
     *         B[i * n + j] = alpha * B[i * n + j];
     *     }
     *
     * The key observation: when we process row i, we use B[k][j] for k > i.
     * But B[k][j] hasn't been modified yet at this point if we go from i=0 upward,
     * because we're modifying B[i][j] and reading B[k][j] where k > i.
     *
     * So if we iterate i from 0 to m-1, when we're at row i, rows k > i have NOT
     * been modified yet. This means we're using the ORIGINAL B values for the
     * contributions from rows k > i. But that's NOT what a typical trmm does.
     *
     * Wait, let me think again. The operation is B <- alpha * (I + L) * B where L
     * is strictly lower triangular. Let's denote the result as C where:
     * C[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} L[k][i] * B[k][j])
     *
     * This uses the original B[k][j] values, not the updated ones. So the order
     * of iteration over i doesn't matter for correctness if we use the original
     * B values. But the reference code modifies B in place, and when it processes
     * row i, it reads B[k][j] for k > i. If those rows haven't been modified yet,
     * they still contain original values. If we go i from 0 to m-1, then rows
     * k > i are not yet modified, so we read original values. That's correct.
     *
     * Alternatively, if we go i from m-1 down to 0, rows k > i HAVE been modified,
     * so we'd read modified values, which would be wrong.
     *
     * So we must iterate i from 0 to m-1 (ascending) to ensure we read the
     * original B[k][j] values for k > i.
     */
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j];
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
