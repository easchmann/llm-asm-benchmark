/*
 * syrk -- symmetric rank-k update
 *
 *        C <- alpha * A * A^T + beta * C
 *
 *   C : n x n, row-major (element (i,j) is at C[i*n + j])
 *   A : n x m, row-major (element (i,k) is at A[i*m + k])
 *
 * Only the lower triangle of C (j <= i), diagonal included, is updated;
 * the strict upper triangle is left untouched.
 *
 * No standard-library headers are required.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    const long NB = 16;                 /* row-tile size for cache blocking */
    long i0, j0, i1, j1, i, j, k, jtop;

    if (n <= 0 || m <= 0) return;

    /*
     * alpha == 0 : A does not contribute at all, the answer is beta * C.
     * (Handled separately so that neither A nor C is read unnecessarily,
     *  which also keeps NaNs in C from propagating when beta is 0.)
     */
    if (alpha == 0.0) {
        if (beta == 1.0) return;                       /* nothing to do */

        for (i = 0; i < n; ++i) {
            double *ci = C + i * n;

            if (beta == 0.0) {
                for (j = 0; j <= i; ++j) ci[j] = 0.0;
            } else {
                for (j = 0; j <= i; ++j) ci[j] *= beta;
            }
        }
        return;
    }

    /*
     * General case.  Rows of A are visited in tiles of NB so that at most
     * 2*NB rows of A are live at once and get reused for all NB*NB dot
     * products of a tile pair.  Each dot product still accumulates over the
     * full range k = 0 .. m-1 in natural order.
     */
    for (i0 = 0; i0 < n; i0 += NB) {
        i1 = i0 + NB;
        if (i1 > n) i1 = n;

        for (j0 = 0; j0 <= i0; j0 += NB) {
            j1 = j0 + NB;
            if (j1 > n) j1 = n;

            for (i = i0; i < i1; ++i) {
                const double *ai = A + i * m;
                double       *ci = C + i * n;

                /* j stays in its tile and never crosses the diagonal */
                jtop = (i < j1 - 1) ? i : j1 - 1;

                for (j = j0; j <= jtop; ++j) {
                    const double *aj = A + j * m;
                    double s = 0.0;

                    for (k = 0; k < m; ++k)
                        s += ai[k] * aj[k];

                    s *= alpha;

                    /* beta == 0 must not read C[i,j] (BLAS semantics) */
                    ci[j] = (beta == 0.0) ? s : s + beta * ci[j];
                }
            }
        }
    }
}
