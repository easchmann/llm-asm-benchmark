void trmm(long m, long n, double alpha, const double *A, double *B);

/*
 * trmm: B := alpha * A^T * B
 *
 * A is m x m, row-major, unit lower triangular: only the entries A[k][i]
 * with k > i are used.  The diagonal is implicitly 1 and all other entries
 * of A are ignored.  B is m x n, row-major, and is overwritten in place.
 *
 * Entrywise:
 *   X[i][j] = alpha * sum_k A[k][i] * B[k][j]
 *           = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 * Rows are processed top-down.  When row i is finally overwritten, every
 * row k > i that contributes to it is untouched, so the in-place result is
 * identical to the naive matrix product.  (A bottom-up order would be
 * wrong: it would feed already-transformed rows back into the sums.)
 *
 * alpha is folded into the diagonal term and into the multipliers
 * alpha*A[k][i], so no separate scaling pass over B is required.  Note that
 * the rows k > i used by row i must still hold their original data; since
 * those rows are written later (they are processed at their own turn), the
 * ordering above gives exactly X[i][j] = (alpha * A^T B)[i][j].
 *
 * Columns of B are traversed in blocks so that the inner loops operate on
 * compact contiguous chunks of memory that stay cache-resident over the
 * m*(m-1)/2 rank-1 updates.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long NB = 32;              /* column block width (in doubles) */

    for (long jb = 0; jb < n; jb += NB) {
        long nb = n - jb;
        if (nb > NB) {
            nb = NB;
        }

        for (long i = 0; i < m; ++i) {
            double *Bi = B + i * n + jb;

            /* Diagonal part: X[i][j] = alpha * B[i][j]. */
            for (long j = 0; j < nb; ++j) {
                Bi[j] *= alpha;
            }

            /* A column i of A: entry (k, i) lives at A[k*m + i]. */
            const double *Ai = A + i;

            for (long k = i + 1; k < m; ++k) {
                const double a = alpha * Ai[k * m];
                const double *Bk = B + k * n + jb;

                /* X[i][] += (alpha * A[k][i]) * B[k][]  (rows k > i are untouched) */
                for (long j = 0; j < nb; ++j) {
                    Bi[j] += a * Bk[j];
                }
            }
        }
    }
}
