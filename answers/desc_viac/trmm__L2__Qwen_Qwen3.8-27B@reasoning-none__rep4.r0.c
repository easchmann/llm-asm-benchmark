#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * B = alpha * A^T * B
     *
     * A is m x m unit lower triangular, stored row-major.
     * Only the strictly lower part of A is meaningful (k > i for A[k][i]).
     * The diagonal of A is taken to be 1 (implicit).
     *
     * A^T is upper triangular: (A^T)[i][k] = A[k][i] for k > i, and (A^T)[i][i] = 1.
     *
     * (A^T * B)[i][j] = sum_{k=0}^{m-1} (A^T)[i][k] * B[k][j]
     *                   = sum_{k=0}^{m-1} A[k][i] * B[k][j]  where A[i][i] = 1
     *
     * But since A is unit lower triangular:
     *   For k > i: A[k][i] is stored in A (row-major: A[k*m + i])
     *   For k == i: A[k][i] = 1 (diagonal, implicit)
     *   For k < i: A[k][i] = 0 (upper triangular part is zero)
     *
     * So: (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     *   where A[i][i] = 1, and for k > i, A[k][i] = A[k*m + i]
     *
     * Then multiply by alpha.
     *
     * We compute this in-place. Since B is overwritten, we need to be careful.
     * Let's compute into a temporary or compute in a way that doesn't corrupt values we still need.
     *
     * Looking at the structure: (A^T * B)[i][j] depends on B[k][j] for k >= i.
     * So if we process rows from bottom to top (i from m-1 down to 0), when computing row i of the result,
     * we need B[k][j] for k >= i. But we are overwriting B[i][j], not B[k][j] for k > i.
     * Since we process from bottom to top, when we compute row i, rows i+1, i+2, ..., m-1 have already been
     * overwritten with their final values. But we need the ORIGINAL B[k][j] for k >= i.
     *
     * So bottom-to-top doesn't work directly because we need original values of rows below.
     *
     * Let's think again. Row i of the result uses rows i, i+1, ..., m-1 of the original B.
     * Row i+1 of the result uses rows i+1, i+2, ..., m-1 of the original B.
     *
     * If we compute from top to bottom (i = 0, 1, ..., m-1):
     *   When computing row i, we need original B[i][j], B[i+1][j], ..., B[m-1][j].
     *   Rows 0..i-1 have been overwritten, but we don't need them for row i.
     *   Rows i..m-1 have NOT been overwritten yet, so they still hold original values.
     *   So top-to-bottom works!
     *
     * Algorithm:
     * For i from 0 to m-1:
     *   For j from 0 to n-1:
     *     sum = 0
     *     For k from i to m-1:
     *       if k == i: a_val = 1.0
     *       else: a_val = A[k*m + i]
     *       sum += a_val * B[k*n + j]
     *     B[i*n + j] = alpha * sum
     */
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            // Diagonal contribution: A[i][i] = 1, so 1 * B[i][j]
            sum += B[i * n + j];
            // Off-diagonal contributions: k > i, A[k][i] is stored
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
