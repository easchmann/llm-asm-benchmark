/* TRSM-like routine: B <- alpha * (unit lower triangular A) applied as
 *
 *   B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
 *
 * A is m x m, B is m x n, both row-major.  Only strictly-subdiagonal
 * entries of A are read.
 *
 * Implementation notes:
 *  - Computation is reorganized into axpy form so that the innermost
 *    loop walks contiguous memory of B (row-major), which lets gcc
 *    auto-vectorize it cleanly.
 *  - Rows are processed bottom-up in blocks: for a block of rows, the
 *    contribution from all already-finalized rows farther down is
 *    applied first (the panel update), then the small within-block
 *    triangular solve is done from the last row of the block upward.
 *  - Block-local restrict pointers help the compiler; A and B are
 *    guaranteed by the caller not to overlap.
 */

#pragma GCC optimize("O3", "tree-vectorize", "unroll-loops")

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double *restrict aA = A;
    double *restrict aB = B;
    const long nb = 64;

    long ihi = m;
    while (ihi > 0) {
        long ilo = ihi - nb;
        if (ilo < 0)
            ilo = 0;

        /* Panel update: apply contributions from every already final
         * row k in [ihi, m) to all rows r of the current block.
         * For each k this is a rank-1 style update over the block
         * rows, with contiguous access along each B row. */
        for (long k = ihi; k < m; k++) {
            const double *restrict Bk = aB + k * n;
            for (long r = ilo; r < ihi; r++) {
                const double ark = aA[k * m + r];
                double *restrict Br = aB + r * n;
                for (long j = 0; j < n; j++)
                    Br[j] += ark * Bk[j];
            }
        }

        /* Within-block triangular solve, bottom-up: row r depends only
         * on rows below it inside the block (already finalized here)
         * and rows below the block (already finalized above). */
        for (long r = ihi - 1; r >= ilo; r--) {
            double *restrict Br = aB + r * n;

            /* scale by alpha */
            if (alpha != 1.0) {
                for (long j = 0; j < n; j++)
                    Br[j] *= alpha;
            }

            /* accumulate from rows below within the block */
            for (long k = r + 1; k < ihi; k++) {
                const double ark = aA[k * m + r];
                const double *restrict Bk = aB + k * n;
                for (long j = 0; j < n; j++)
                    Br[j] += ark * Bk[j];
            }
        }

        ihi = ilo;
    }
}
