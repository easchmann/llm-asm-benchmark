#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    /*
     * Compute B <- alpha * A^T * B
     *
     * A is m x m, unit lower triangular.
     * A is stored row-major with m columns.
     * A^T is upper triangular (unit upper triangular).
     * 
     * Let C = A^T * B.
     * C(i, j) = sum_k A^T(i, k) * B(k, j)
     *          = sum_k A(k, i) * B(k, j)
     *
     * Since A is unit lower triangular:
     *   A(k, i) is non-zero only when k >= i (k > i gives the stored entries, k == i gives 1).
     *   So A(k, i) = 0 for k < i.
     *
     * Therefore: C(i, j) = sum_{k=i}^{m-1} A(k, i) * B(k, j)
     *
     * Then B(i, j) = alpha * C(i, j)
     *
     * Note: We need to be careful because B is being overwritten in place.
     * If we compute in the order i from 0 to m-1, then when computing C(i,j),
     * we need B(k,j) for k >= i. If we overwrite B(i,j) before it's needed for
     * smaller i values, we'd have a problem. But here k >= i, so B(i,j) itself
     * is used when computing C(i,j) (for k=i term: A(i,i)=1 * B(i,j)).
     * 
     * Let's think about the dependency:
     * C(i,j) depends on B(k,j) for k = i, i+1, ..., m-1.
     * 
     * If we process i from m-1 down to 0:
     *   When computing C(i,j), we need B(k,j) for k >= i.
     *   B(i,j) will be overwritten after we've used it in the sum.
     *   But B(k,j) for k > i have already been overwritten (if we go from m-1 down).
     *   That's a problem!
     *
     * If we process i from 0 up to m-1:
     *   When computing C(i,j), we need B(k,j) for k >= i.
     *   B(k,j) for k > i have NOT yet been overwritten (since we're going upward).
     *   B(i,j) is about to be overwritten, but we use it in the sum first.
     *   This works!
     *
     * So iterate i from 0 to m-1.
     */
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            /* sum over k from i to m-1 of A(k, i) * B(k, j) */
            for (long k = i; k < m; k++) {
                /* A(k, i): row k, column i of A, which has m columns */
                /* A is unit lower triangular, so A(k,i) for k > i is stored, A(i,i)=1 */
                double a_val;
                if (k == i) {
                    a_val = 1.0;
                } else {
                    a_val = A[k * m + i];
                }
                /* B(k, j): row k, column j of B, which has n columns */
                double b_val = B[k * n + j];
                sum += a_val * b_val;
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
