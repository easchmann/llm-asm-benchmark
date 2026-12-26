/*  B <- alpha * A^T * B
 *
 *  A : m x m, unit lower triangular (diagonal == 1), row-major
 *  B : m x n, row-major, overwritten in place
 *
 *  Elementwise, for 0 <= i < m and 0 <= j < n:
 *
 *      B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 *  Entries of A at or above the diagonal are never read: the unit
 *  diagonal is handled implicitly (coefficient 1).
 *
 *  The loop nest is blocked into mb x nb tiles of B.  For a tile of
 *  output rows [i0, i0+mb) only rows i0..m-1 of B are needed, and rows
 *  below the tile are not touched until later tiles (tiles are visited
 *  top-down), so the update is done in place through a small tile
 *  accumulator.  Contributions of every row k are applied in increasing
 *  k order, matching a plain reference summation.
 */

#define MB 32
#define NB 64

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i0, j0;

    for (i0 = 0; i0 < m; i0 += MB) {
        long mb = m - i0;
        if (mb > MB) mb = MB;

        for (j0 = 0; j0 < n; j0 += NB) {
            long nb = n - j0;
            if (nb > NB) nb = NB;

            double acc[MB][NB];
            long i, j, k;

            /* Start from the unit-diagonal contribution: identical tile of B. */
            for (i = 0; i < mb; i++) {
                const double *src = B + (i0 + i) * n + j0;
                double *dst = acc[i];
                for (j = 0; j < nb; j++) {
                    dst[j] = src[j];
                }
            }

            /* Strictly-below-diagonal part of A inside the current tile:
             * row (i0+k) of A contributes to output rows i0..i0+k-1. */
            for (k = 1; k < mb; k++) {
                const double *ak = A + (i0 + k) * m + i0;   /* ak[0..k-1] */
                const double *bk = B + (i0 + k) * n + j0;   /* nb entries  */
                for (i = 0; i < k; i++) {
                    double ai = ak[i];
                    double *aci = acc[i];
                    for (j = 0; j < nb; j++) {
                        aci[j] += ai * bk[j];
                    }
                }
            }

            /* Rows below the tile: every such row is a rank-1 update of the
             * whole tile (k > i is guaranteed here for all i in the tile). */
            for (k = i0 + mb; k < m; k++) {
                const double *ak = A + k * m + i0;   /* mb entries */
                const double *bk = B + k * n + j0;   /* nb entries */
                for (i = 0; i < mb; i++) {
                    double ai = ak[i];
                    double *aci = acc[i];
                    for (j = 0; j < nb; j++) {
                        aci[j] += ai * bk[j];
                    }
                }
            }

            /* Scale by alpha and write the finished tile back to B. */
            for (i = 0; i < mb; i++) {
                double *dst = B + (i0 + i) * n + j0;
                const double *src = acc[i];
                for (j = 0; j < nb; j++) {
                    dst[j] = alpha * src[j];
                }
            }
        }
    }
}
