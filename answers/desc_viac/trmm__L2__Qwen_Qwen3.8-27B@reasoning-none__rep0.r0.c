#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     * where A is m x m unit lower triangular (diagonal = 1, only strictly lower
     * triangle is stored/used; entries above diagonal are ignored).
     * A is stored row-major: A[i][k] = A[i*m + k]
     * B is stored row-major: B[i][j] = B[i*n + j]
     *
     * Since A is unit lower triangular, A^T is unit upper triangular.
     * Element (i,j) of A^T is A[j][i] if i > j (since A[j][i] is below diagonal
     * when j > i... wait, let me think carefully).
     *
     * A is lower triangular: A[k][i] is nonzero only when k >= i (k >= i means
     * row >= col, i.e., below or on diagonal). The diagonal is 1, and strictly
     * lower entries (k > i) are stored. Entries with k < i (above diagonal) are
     * ignored.
     *
     * A^T has element (i, j) = A[j][i].
     * For A^T to be upper triangular (which it should be, since A is lower),
     * A^T[i][j] is nonzero only when j >= i.
     * A^T[i][j] = A[j][i]. This is nonzero when j >= i (row j >= col i in A,
     * i.e., below or on diagonal). When j == i, A[j][i] = 1 (diagonal).
     * When j > i, A[j][i] is the strictly lower triangle entry.
     * When j < i, A[j][i] would be above diagonal in A, so it's 0 (ignored).
     *
     * So (A^T * B)[i][j] = sum over k of A^T[i][k] * B[k][j]
     * = sum over k where k >= i of A^T[i][k] * B[k][j]
     * = sum over k where k >= i of A[k][i] * B[k][j]
     *
     * For k = i: A[i][i] = 1, so term is B[i][j]
     * For k > i: A[k][i] is the stored lower triangle entry
     * For k < i: A[k][i] = 0 (above diagonal), no contribution
     *
     * So: (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
     *
     * And B_new[i][j] = alpha * (A^T * B)[i][j]
     *
     * We need to be careful about in-place updates. Since we're overwriting B,
     * and the computation for row i of the result depends on rows i, i+1, ..., m-1
     * of the original B, we should process rows in a way that doesn't clobber
     * values we still need.
     *
     * For row i, we need B[i][j], B[i+1][j], ..., B[m-1][j] from the original B.
     * If we process rows from bottom to top (i = m-1 down to 0), then when we
     * compute row i, rows i+1 through m-1 of the result have already been
     * computed and overwritten. But we need the *original* B values for those
     * rows, not the new ones.
     *
     * So we need to process in an order that preserves the original values.
     * If we process from top to bottom (i = 0 to m-1), when computing row i,
     * we need original B[i+1..m-1], which haven't been overwritten yet. But wait,
     * we're overwriting row i of B. The computation for row i uses B[k][j] for
     * k >= i. If we've already overwritten rows 0..i-1, that's fine because we
     * don't need those. We need rows i, i+1, ..., m-1 which are still original.
     *
     * So processing i from 0 to m-1 works: at step i, rows 0..i-1 have been
     * overwritten, but we only need rows i..m-1 which are still original.
     *
     * However, within a single row i, we compute all columns j. The formula for
     * B_new[i][j] depends on B[i][j], B[i+1][j], ..., B[m-1][j] — all from the
     * same column j but different rows. These are independent across columns
     * in the sense that B_new[i][j] only depends on original B values in column
     * j, rows i..m-1. So we can compute each column independently, or process
     * all columns for a given row.
     *
     * Let me just do the straightforward double loop. For each row i (0 to m-1),
     * for each column j (0 to n-1):
     *   sum = B[i*n + j]  (the diagonal contribution, A[i][i]=1)
     *   for k = i+1 to m-1:
     *       sum += A[k*m + i] * B[k*n + j]
     *   B[i*n + j] = alpha * sum
     *
     * But wait — when we update B[i*n + j], does that affect subsequent
     * computations? For the same row i, different columns j are independent.
     * For the next row i+1, we need original B[i+1..m-1], not B[i]. So
     * overwriting row i doesn't affect row i+1's computation. Good.
     *
     * This is O(m^2 * n) which is fine.
     */
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            /* Diagonal term: A[i][i] = 1, so contribution is B[i][j] */
            sum += B[i * n + j];
            /* Terms from k = i+1 to m-1: A[k][i] * B[k][j] */
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
