/*
 * trmm.c
 *
 *     void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * Computes   B := alpha * A^T * B
 *
 *   A : m x m, row-major, unit lower triangular.  The diagonal is implicitly
 *       1 (never read) and only the strictly lower triangular entries
 *       A[k][i] with k > i are meaningful; everything else must be ignored.
 *   B : m x n, row-major, overwritten in place.  A and B do not overlap.
 *
 * With U = A^T (unit upper triangular) the result is
 *
 *        R[i][j] = alpha * ( B[i][j] + sum_{k = i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 * In-place strategy
 * -----------------
 * Rows of B act as *sources* in increasing order of their row index k.  While
 * row k is being used as a source only the rows i < k have been written so
 * far, so row k still holds its original contents.  Row k adds
 * A[k][i] * row_k to every row i < k.  Row i has been a source already (at
 * step i) and thereafter is only accumulated to, so no value that is still
 * needed is ever destroyed.
 *
 * The contributions to row i arrive for increasing k, i.e. in exactly the
 * order used by the formula above, and the scaling by alpha is applied once
 * at the end, so the arithmetic (and therefore the rounding) matches that of
 * a direct evaluation of the formula.
 *
 * The updates are executed one column panel of width NB at a time; column
 * blocking only touches the selected columns, hence it does not disturb the
 * "row k still is untouched" invariant, while it keeps the panel that is
 * touched over and over inside the cache.  The inner loop is a plain axpy over
 * a contiguous run of the row, which the compiler can vectorize well.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long NB = 64L;          /* panel width in columns (64 doubles) */

    for (long jb = 0; jb < n; jb += NB) {
        long jlen = n - jb;

        if (jlen > NB)
            jlen = NB;

        for (long k = 0; k < m; ++k) {
            const double *bk = B + k * n + jb;   /* source row segment */

            for (long i = 0; i < k; ++i) {
                const double a = A[k * m + i];   /* A[k][i], strictly lower */
                double *bi = B + i * n + jb;     /* destination row segment */

                for (long j = 0; j < jlen; ++j)
                    bi[j] += a * bk[j];
            }
        }
    }

    /* Final scaling B *= alpha (skipped when it would be a no-op). */
    if (alpha != 1.0) {
        const long total = m * n;

        for (long j = 0; j < total; ++j)
            B[j] *= alpha;
    }
}
