#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B = alpha * A^T * B
     *
     * A is m x m, unit lower triangular (row-major).
     * B is m x n (row-major).
     *
     * A is unit lower triangular: diagonal = 1, only entries below diagonal are used.
     * Element (k, i) of A (row k, column i) is stored at A[k*m + i].
     * A is lower triangular, so A[k][i] is non-zero only when k >= i.
     *
     * We need to compute C = A^T * B, where C[i][j] = sum over k of A^T[i][k] * B[k][j]
     * A^T[i][k] = A[k][i]
     * So C[i][j] = sum over k of A[k][i] * B[k][j]
     *
     * Since A is unit lower triangular, A[k][i] is non-zero only when k >= i (and k,i in [0,m)).
     * Also, when k == i, A[k][i] = 1 (unit diagonal).
     *
     * So C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     * where for k == i, A[k][i] = 1.
     *
     * Then B_new[i][j] = alpha * C[i][j]
     *
     * We need to compute this in-place. Since we're reading B[k][j] for k >= i, and writing B[i][j],
     * we need to be careful. If we process i from 0 to m-1, when computing row i of the result,
     * we read B[k][j] for k >= i. Row k > i hasn't been overwritten yet if we go in increasing order
     * of i? Wait, no: if we overwrite B[i][j] first, then when we later need B[i][j] as part of
     * computing B[i-1][j], we'd have a problem. Let's think again.
     *
     * C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
     *
     * If we compute i in increasing order (0, 1, 2, ...), then when computing C[0][j], we need
     * B[0][j], B[1][j], ..., B[m-1][j]. After computing C[0][j], we store it in B[0][j].
     * Then when computing C[1][j], we need B[1][j], B[2][j], ..., B[m-1][j]. B[0][j] is no longer
     * needed. So this works! We process i from 0 to m-1, and for each i, we compute the new value
     * of B[i][j] using the original values of B[k][j] for k >= i. Since we've only overwritten
     * B[0..i-1][j] so far, and we're reading B[i..m-1][j], there's no conflict.
     *
     * Wait, let me double-check. When i=0, we read B[0][j], B[1][j], ..., B[m-1][j] and write
     * to B[0][j]. When i=1, we read B[1][j], B[2][j], ..., B[m-1][j] and write to B[1][j].
     * B[1][j] was not overwritten in the i=0 step (we only wrote B[0][j]). So yes, this is safe.
     */
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            /* k ranges from i to m-1 */
            for (long k = i; k < m; k++) {
                double a_val;
                if (k == i) {
                    a_val = 1.0;
                } else {
                    a_val = A[k * m + i];
                }
                sum += a_val * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
