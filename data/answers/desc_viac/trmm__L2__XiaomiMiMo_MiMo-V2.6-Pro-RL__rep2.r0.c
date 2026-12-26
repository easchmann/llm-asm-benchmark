/*
 * trmm.c -- B := alpha * A^T * B
 *
 *   A : m x m unit lower triangular, row-major (m columns).
 *       Only the strictly lower entries A(k,i), k > i, are referenced;
 *       the diagonal is implicitly 1 and everything else is ignored.
 *   B : m x n, row-major (n columns).  It holds the input and is
 *       overwritten with the result.  A and B never overlap.
 *
 * Derivation:
 *   A unit lower triangular  =>  A^T is unit upper triangular, so
 *
 *       (A^T B)(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j)
 *
 *   Row i of the output only needs rows k >= i of the input, hence the
 *   rows can be updated in place while sweeping i upwards: when row i is
 *   written, every row k > i that it read is still untouched, and rows
 *   that are read later (k >= i') for i' > i are never overwritten
 *   before they are read.
 *
 *   alpha is applied as a final pass, keeping the accumulation identical
 *   to the plain definition (sum first, then scale).
 *
 * Plain C11; no inline assembly, no intrinsics, no library code needed.
 */

#define TRMM_TILE 64   /* columns processed per cache-friendly pass */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, j, k;
    long jb, jend, jw;

    if (m <= 0 || n <= 0) {
        return;
    }

    /* Windows of columns of B keep the working set small and let the
     * inner loops stream contiguous data.  Columns are independent, so
     * processing them one window at a time is equivalent. */
    for (jb = 0; jb < n; jb += TRMM_TILE) {

        jend = jb + TRMM_TILE;
        if (jend > n) {
            jend = n;
        }
        jw = jend - jb;

        /* ---- A^T B for the columns [jb, jend) --------------------- */
        for (i = 0; i < m; ++i) {
            double *Bi = B + i * n + jb;

            /* strictly lower part of column i of A: entries A(k,i), k > i */
            for (k = i + 1; k < m; ++k) {
                const double *Bk = B + k * n + jb;
                double a = A[k * m + i];

                for (j = 0; j < jw; ++j) {
                    Bi[j] += a * Bk[j];
                }
            }
        }

        /* ---- final scaling: B <- alpha * B ------------------------ */
        if (alpha != 1.0) {
            for (i = 0; i < m; ++i) {
                double *Bi = B + i * n + jb;

                for (j = 0; j < jw; ++j) {
                    Bi[j] *= alpha;
                }
            }
        }
    }
}
