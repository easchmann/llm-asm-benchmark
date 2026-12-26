/* trmm.c
 *
 * Computes B = alpha * A^T * B, where A is m x m unit lower triangular
 * (only the strictly lower part is meaningful) and B is m x n.
 * Matrices are row-major.
 *
 * Mathematical detail:
 *   (A^T B)[i][j] = sum_k A[k][i] * B[k][j]
 * Since A is unit lower triangular, A[k][i] is nonzero only for k >= i,
 * with A[i][i] = 1. Hence:
 *   B_new[i][j] = alpha * ( B_old[i][j] + sum_{k>i} A[k][i] * B_old[k][j] )
 *
 * In-place update order: rows are processed from i = 0 up to m-1.
 * Row i of the result depends only on old rows k >= i, and at the time
 * row i is computed, only rows 0..i-1 have been overwritten, none of
 * which are needed. Thus the update is safe to perform in place.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, j, k;

    for (i = 0; i < m; i++) {
        /* Row i of the result:
         * B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
         * Rows k > i are still the original values (untouched so far),
         * so the accumulation can be done directly in place. */
        for (j = 0; j < n; j++) {
            double s = B[i * n + j];
            for (k = i + 1; k < m; k++) {
                s += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * s;
        }
    }
}
