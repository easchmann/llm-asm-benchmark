#include <math.h>

/*
 * Computes B = alpha * A^T * B, where
 *   A is an m x m unit lower triangular matrix stored row-major
 *     (diagonal taken as 1, only strictly lower entries used),
 *   B is an m x n matrix stored row-major, overwritten in place.
 *
 * Element (i,j) of an r x c row-major matrix M is M[i*c + j].
 *
 * Derivation:
 *   B_new(i, j) = alpha * sum_k A^T(i,k) * B(k, j)
 *               = alpha * sum_k A(k, i) * B(k, j)
 *   Since A is unit lower triangular, A(k,i) is nonzero only for k >= i
 *   (diagonal contributes A(i,i) = 1):
 *   B_new(i, j) = alpha * ( B(i, j) + sum_{k>i} A(k, i) * B(k, j) )
 *
 * In-place algorithm:
 *   1. Scale B by alpha. Every row of the result is alpha times the
 *      original row plus alpha-scaled contributions from rows below,
 *      so factoring alpha into B first is exact.
 *   2. Process rows k = m-1 down to 0. When row k is reached it is
 *      already final (it has absorbed all contributions from rows
 *      below it), so we can safely add A(k, i) * (final) row k into
 *      every row i < k without needing a copy of the original B.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long total = m * n;
    long k, i, j, t;

    /* Step 1: scale B by alpha. */
    for (t = 0; t < total; ++t) {
        B[t] *= alpha;
    }

    /* Step 2: accumulate contributions from lower rows. */
    for (k = m - 1; k >= 0; --k) {
        const double *Bk = B + k * n;   /* final row k */
        const double *Ak = A + k * m;   /* row k of A  */

        for (i = 0; i < k; ++i) {
            double a = Ak[i];           /* A(k, i), defined only for i < k */
            double *Bi = B + i * n;

            if (a == 0.0) {
                continue;               /* nothing to add */
            }

            for (j = 0; j < n; ++j) {
                Bi[j] += a * Bk[j];
            }
        }
    }
}
