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
 *   (the diagonal contributes A(i,i) = 1):
 *   B_new(i, j) = alpha * ( B_orig(i, j) + sum_{k>i} A(k, i) * B_orig(k, j) )
 *
 * In-place algorithm (forward sweep over rows):
 *   Process rows i = 0 .. m-1 in increasing order.
 *   When row i is reached:
 *     - Rows > i have not been modified yet, so they hold the
 *       ORIGINAL values of B.
 *     - Scale row i by alpha (this accounts for both the alpha factor
 *       and the unit diagonal A(i,i) = 1 term).
 *     - For each k > i, add A(k, i) * original row k into row i.
 *   After this, row i is final. Only rows <= i are ever overwritten,
 *   so subsequent iterations still read untouched, original rows.
 *   No temporary copy of B is needed.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, k, j;

    for (i = 0; i < m; ++i) {
        double *Bi = B + i * n;

        /* Diagonal (unit) term and alpha factor: row i *= alpha. */
        for (j = 0; j < n; ++j) {
            Bi[j] *= alpha;
        }

        /* Contributions from strictly-lower entries A(k, i), k > i.
           Rows k > i are still original at this point. */
        for (k = i + 1; k < m; ++k) {
            double a = A[k * m + i];    /* A(k, i) */

            if (a == 0.0) {
                continue;               /* nothing to add */
            }

            {
                const double *Bk = B + k * n;
                for (j = 0; j < n; ++j) {
                    Bi[j] += a * Bk[j];
                }
            }
        }
    }
}
