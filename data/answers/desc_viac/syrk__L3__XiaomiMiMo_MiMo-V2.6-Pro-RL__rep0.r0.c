/*
 * C := alpha * A * A^T + beta * C          (BLAS-like syrk)
 *
 * C is an n x n matrix, A an n x m matrix, both stored row-major
 * (element (i, j) of a matrix with c columns is at index i*c + j).
 *
 * Only the lower triangle of C (elements with j <= i, including the
 * diagonal) is updated; every entry with j > i keeps its old value.
 *
 * The algorithm is blocked over the rows of C, the columns of C and the
 * reduction index m.  For each tile of C the matching tiles of A are
 * gathered into a small scratch buffer packed in transposed form (the
 * column index of C is the fastest running index there), so that the
 * innermost loop performs one multiply-add per element on a contiguous
 * run of a row of C.  A tile of at most NB x NB doubles plus a tile of
 * at most KB x NB doubles is all the extra memory that is needed.
 *
 * The terms of every dot product are accumulated for strictly increasing
 * k, i.e. exactly in the order of a naive (i, j, k) loop, so the result
 * only differs from such a loop by the usual contraction of a*b+c into a
 * fused multiply-add.
 */

#define NB 48                 /* block of rows and columns of C    */
#define KB 48                 /* block of the reduction index m    */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    double acc[NB][NB];       /* acc[r][s] : (i0+r) . (j0+s) so far           */
    double pb[KB][NB];        /* pb[t][s]  : A[(j0+s)*m + (k0+t)], packed     */
    long nrow[NB];            /* number of used entries of acc[r]             */
    long i0, j0, k0;

    for (i0 = 0; i0 < n; i0 += NB) {
        const long i1 = (n - i0 < NB) ? n : i0 + NB;
        const long ni = i1 - i0;
        long r, s, t;

        /* Every needed column satisfies j < i1, so the blocks below cover
           exactly the columns that have to be updated for these rows. */
        for (j0 = 0; j0 < i1; j0 += NB) {
            const long j1 = (i1 - j0 < NB) ? i1 : j0 + NB;
            const long nj = j1 - j0;

            /* Initialise the accumulators of the entries below/on the
               diagonal only; the rest of the tile is never touched. */
            for (r = 0; r < ni; ++r) {
                long lim = (i0 + r) - j0 + 1;   /* columns j0 .. i            */
                long nr = (lim > 0) ? ((lim < nj) ? lim : nj) : 0L;

                nrow[r] = nr;
                for (s = 0; s < nr; ++s) acc[r][s] = 0.0;
            }

            for (k0 = 0; k0 < m; k0 += KB) {
                const long k1 = (m - k0 < KB) ? m : k0 + KB;
                const long nk = k1 - k0;

                /* Pack  pb[t][s] = A[(j0 + s)*m + (k0 + t)] */
                for (s = 0; s < nj; ++s) {
                    const double *src = A + (j0 + s) * m + k0;
                    for (t = 0; t < nk; ++t) pb[t][s] = src[t];
                }

                /* acc[r][s] += A[i0+r][k0+t] * pb[t][s] */
                for (r = 0; r < ni; ++r) {
                    const long nr = nrow[r];
                    const double *arow;
                    double *ac;

                    if (nr == 0) continue;
                    arow = A + (i0 + r) * m + k0;
                    ac = acc[r];

                    for (t = 0; t < nk; ++t) {
                        const double av = arow[t];
                        const double *pbr = pb[t];
                        for (s = 0; s < nr; ++s) ac[s] += av * pbr[s];
                    }
                }
            }

            /* C[i][j] := alpha * acc[i][j] + beta * C[i][j] */
            for (r = 0; r < ni; ++r) {
                const long nr = nrow[r];
                double *crow, *ac;

                if (nr == 0) continue;
                crow = C + (i0 + r) * n + j0;
                ac = acc[r];

                if (beta == 0.0) {
                    for (s = 0; s < nr; ++s) crow[s] = alpha * ac[s];
                } else {
                    for (s = 0; s < nr; ++s)
                        crow[s] = alpha * ac[s] + beta * crow[s];
                }
            }
        }
    }
}
