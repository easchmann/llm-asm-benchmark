/*
 * trmm.c
 *
 *      B <- alpha * A^T * B        (in place)
 *
 * A : m x m, row-major, unit lower triangular -- only the strictly lower
 *     part is used, A[k][i] for k > i.  The diagonal is implicitly 1 and the
 *     entries at and above the diagonal are ignored.
 * B : m x n, row-major, overwritten with the result.
 *
 * Row i of B is produced as
 *
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 * Rows are produced in increasing order of i, and every expression for row i
 * only reads rows k > i, which are updated strictly afterwards.  Hence all
 * products use the original values of B and the whole update can be done in
 * place.
 *
 * The loop nest is blocked over the columns of B, over the rows of B that are
 * written, and over the rows of B that are read, so that the repeated sweeps
 * over B stay inside the cache.  The blocking is arranged such that, for each
 * scalar result, products are still accumulated in increasing order of k --
 * exactly like the plain three-level loop nest -- so the arithmetic is
 * unchanged.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double * restrict Ap = A;
    double * restrict Bp = B;

    const long lda = m;   /* row stride of A (A is m x m) */
    const long ldb = n;   /* row stride of B (B is m x n) */

    enum { MB = 32, NB = 64, KB = 32 };   /* blocking: performance only */

    for (long jb = 0; jb < n; jb += NB) {
        long je = jb + NB;
        if (je > n) {
            je = n;
        }
        const long len = je - jb;

        for (long ib = 0; ib < m; ib += MB) {
            long ie = ib + MB;
            if (ie > m) {
                ie = m;
            }

            /* 1) Rows k with i < k < ie: they belong to the same output block
             *    and are modified only when their own row is reached, so they
             *    still hold their original values here. */
            for (long i = ib; i + 1 < ie; ++i) {
                double *bi = Bp + i * ldb + jb;
                for (long k = i + 1; k < ie; ++k) {
                    const double a = Ap[k * lda + i];
                    const double *bk = Bp + k * ldb + jb;
                    for (long j = 0; j < len; ++j) {
                        bi[j] += a * bk[j];
                    }
                }
            }

            /* 2) Rows k >= ie: they are written only when their own output
             *    block is processed, i.e. later in this very loop. */
            for (long kb = ie; kb < m; kb += KB) {
                long ke = kb + KB;
                if (ke > m) {
                    ke = m;
                }
                for (long k = kb; k < ke; ++k) {
                    const double *bk = Bp + k * ldb + jb;
                    for (long i = ib; i < ie; ++i) {
                        const double a = Ap[k * lda + i];
                        double *bi = Bp + i * ldb + jb;
                        for (long j = 0; j < len; ++j) {
                            bi[j] += a * bk[j];
                        }
                    }
                }
            }

            /* 3) The complete sum for this row block is now in place:
             *    B[i][j] <- alpha * (B[i][j] + sum_k A[k][i]*B[k][j]). */
            if (alpha != 1.0) {
                for (long i = ib; i < ie; ++i) {
                    double *bi = Bp + i * ldb + jb;
                    for (long j = 0; j < len; ++j) {
                        bi[j] *= alpha;
                    }
                }
            }
        }
    }
}
