/*
 * trmm:  B <- alpha * A^T * B
 *
 * A is m x m, row-major, unit lower triangular: its diagonal is treated as
 * 1 and only the strictly lower entries A[k][i] (k > i) are meaningful;
 * every other entry of A is ignored.
 * B is m x n, row-major, and is overwritten with the result.
 *
 * Because A is unit lower triangular, A^T is unit upper triangular and
 *
 *     (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
 *
 * so the result row i needs only input rows k >= i.  The computation is
 * organised as (for every column strip and for k = 0 .. m-1):
 *
 *     row i  +=  (alpha * A[k][i]) * row k      for all i < k
 *     row k  *=  alpha
 *
 * done with increasing k, which makes it valid in place: while row k is
 * used as a source it still holds its original contents, and it is scaled
 * by alpha only after every contribution containing row k has been applied.
 * The columns are independent, so splitting the problem into column strips
 * is exact and simply improves cache behaviour for large m.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const unsigned long as = (unsigned long)m;   /* row stride of A */
    const unsigned long bs = (unsigned long)n;   /* row stride of B */
    long nb, j0, j1, w, k, i, j;

    if (m < 1 || n < 1) return;

    /* Column-strip width: a strip of w columns touches m*w doubles of B at a
       time; pick w so that this fits comfortably in cache. */
    {
        const unsigned long per_col = 8UL * (unsigned long)m;      /* bytes */
        unsigned long maxw = (per_col > 0UL) ? (524288UL / per_col) : 1UL;
        if (maxw == 0UL) maxw = 1UL;
        nb = (long)maxw;
        if (nb > n) nb = n;
    }

    for (j0 = 0; j0 < n; j0 += nb) {

        j1 = j0 + nb;
        if (j1 > n) j1 = n;
        w = j1 - j0;

        for (k = 0; k < m; ++k) {

            const double *Ak = A + (unsigned long)k * as;
            double *Bk = B + (unsigned long)k * bs + (unsigned long)j0;

            /* Row k adds a contribution to every row above it (i < k), i.e.
               to the entries A[k][i] strictly below the diagonal. */
            for (i = 0; i < k; ++i) {

                const double a = alpha * Ak[i];   /* a = alpha * A[k][i] */
                double *Bi = B + (unsigned long)i * bs + (unsigned long)j0;

                for (j = 0; j < w; ++j)
                    Bi[j] += a * Bk[j];
            }

            /* Row k is no longer needed as a source (all sources of later
               iterations are still unscaled and carry alpha themselves). */
            if (alpha != 1.0) {
                for (j = 0; j < w; ++j)
                    Bk[j] *= alpha;
            }
        }
    }
}
