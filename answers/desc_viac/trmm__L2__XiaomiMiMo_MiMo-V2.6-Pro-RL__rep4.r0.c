/* B := alpha * A^T * B
 *
 * A : m x m unit lower triangular, row-major.  Only the strictly lower part
 *     is used; the diagonal is implicitly 1, the rest of A is ignored.
 * B : m x n, row-major, overwritten with the result.
 */

static inline void row_axpy(long len, double a,
                            double * restrict y, const double * restrict x)
{
    long j;
    for (j = 0; j < len; ++j) {
        y[j] += a * x[j];
    }
}

static inline void row_scale(long len, double a, double * restrict y)
{
    long j;
    for (j = 0; j < len; ++j) {
        y[j] *= a;
    }
}

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, k, j0, jb, panel;

    if (m <= 0 || n <= 0) {
        return;
    }

    /* Columns are handled in panels.  While a panel is processed, the
     * corresponding m x panel slice of B stays in cache, so every pair of
     * rows is visited with good locality.  The panel width is chosen so that
     * this slice is roughly a quarter of a megabyte. */
    panel = 32768L / m;
    if (panel < 8)   panel = 8;
    if (panel > 512) panel = 512;

    for (j0 = 0; j0 < n; j0 += panel) {
        jb = n - j0;
        if (jb > panel) jb = panel;

        /* Rows are visited from top to bottom.  At step k, row k has not been
         * touched yet (only rows below it could be updated later), so it is
         * still the original row of B and can be used to rank-1 update the
         * rows above it:
         *     B[i][..] += A[k][i] * B[k][..]     for all i < k
         * After the sweep the panel holds B + U*B, where U is the strictly
         * upper part of A^T, i.e. it holds A^T*B up to the scaling by alpha. */
        for (k = 0; k < m; ++k) {
            const double *ak = A + (long)k * m;
            const double *bk = B + (long)k * n + j0;

            for (i = 0; i < k; ++i) {
                double a = ak[i];
                row_axpy(jb, a, B + (long)i * n + j0, bk);
            }
        }

        /* B = alpha * (B + U*B) = alpha * A^T * B */
        if (alpha != 1.0) {
            for (i = 0; i < m; ++i) {
                row_scale(jb, alpha, B + (long)i * n + j0);
            }
        }
    }
}
