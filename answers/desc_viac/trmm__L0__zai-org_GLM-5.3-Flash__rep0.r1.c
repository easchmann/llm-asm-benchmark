/* TRMM-like routine: computes
 *
 *   B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
 *
 * where A is m x m unit lower triangular (only strictly-subdiagonal
 * entries are read) and B is m x n, both row-major.
 *
 * Important observation about the reference semantics: when row i is
 * computed, the rows k > i that it reads still hold their ORIGINAL
 * values (they are only overwritten later, when the outer loop reaches
 * them).  Since row r is read as a source only by rows i < r, and those
 * rows are processed FIRST in a top-to-bottom order, an in-place
 * top-down pass is exactly equivalent to the reference: when we process
 * row i, every row k > i is still untouched, and row i itself is never
 * needed as a source afterwards (no row i' > i reads row i; sources of
 * row i' are rows k > i').
 *
 * The innermost loop walks contiguous memory along each B row (axpy
 * form) so gcc can auto-vectorize it; per-row restrict pointers express
 * that distinct rows of B do not alias (A and B do not overlap by
 * contract).
 */

#pragma GCC optimize("O3", "tree-vectorize", "unroll-loops")

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *restrict Bi = B + i * n;

        /* Accumulate the contributions from all rows below.  At this
         * point rows k > i still contain their original values, exactly
         * as in the reference loop nest. */
        for (long k = i + 1; k < m; k++) {
            const double a = A[k * m + i];
            const double *restrict Bk = B + k * n;
            for (long j = 0; j < n; j++)
                Bi[j] += a * Bk[j];
        }

        /* Scale the completed row by alpha (multiplying by 1.0 is an
         * exact no-op, so it can be skipped). */
        if (alpha != 1.0) {
            for (long j = 0; j < n; j++)
                Bi[j] *= alpha;
        }
    }
}
