/*
 * syrk:  C <- alpha * A * A^T + beta * C
 *
 *   C : n x n, row-major (element (i,j) at index i*n + j)
 *   A : n x m, row-major (element (i,j) at index i*m + j)
 *
 * Only the lower triangle of C (j <= i) is read/updated; the entries above
 * the diagonal are left completely untouched.  Accumulations for a given
 * output element run over k = 0 .. m-1 in ascending order.
 *
 * Implementation: the lower triangle is scaled by beta first, then the
 * rank-1 updates  C[:,j] += (alpha*A[:,k]) * A[j,k]  are performed in
 * blocked form.  Panels of A are packed into a stack buffer in transposed
 * order  panel[c*jb + u] = alpha * A[jb0+u][k0+c]  so that the inner loop of
 * the update is a contiguous AXPY on a row of C -- vectoriser friendly and
 * free of reductions (hence no reassociation is needed).
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* C and A are guaranteed not to overlap. */
    double       * restrict Cp = C;
    const double * restrict Ap = A;

    enum { NB = 64, KC = 32 };   /* NB: row/col block, KC: inner (m) block */
    double panel[NB * KC];       /* packed panel, panel[c*jb + u] */

    /* ---- step 1:  C <- beta * C  on the lower triangle ------------- */
    if (beta == 0.0) {
        for (long i = 0; i < n; ++i) {
            double *ci = Cp + i * n;
            for (long j = 0; j <= i; ++j)
                ci[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < n; ++i) {
            double *ci = Cp + i * n;
            for (long j = 0; j <= i; ++j)
                ci[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /* ---- step 2:  C <- C + alpha * A * A^T on the lower triangle ---- */
    for (long jb0 = 0; jb0 < n; jb0 += NB) {
        long jb = n - jb0;
        if (jb > NB) jb = NB;

        for (long k0 = 0; k0 < m; k0 += KC) {
            long kc = m - k0;
            if (kc > KC) kc = KC;

            /* pack the "j-side" rows jb0 .. jb0+jb-1 of A[k0 .. k0+kc),
               transposed and scaled by alpha */
            for (long c = 0; c < kc; ++c) {
                double *pr = panel + c * jb;
                for (long u = 0; u < jb; ++u)
                    pr[u] = alpha * Ap[(jb0 + u) * m + k0 + c];
            }

            /* all block rows at or below this column block */
            for (long ib0 = jb0; ib0 < n; ib0 += NB) {
                long ib = n - ib0;
                if (ib > NB) ib = NB;

                for (long t = 0; t < ib; ++t) {
                    double       *cr = Cp + (ib0 + t) * n + jb0;
                    const double *ar = Ap + (ib0 + t) * m + k0;

                    /* keep only j <= i for the square diagonal block */
                    long last = (ib0 + t) - jb0;
                    if (last > jb - 1) last = jb - 1;
                    if (last < 0) continue;

                    for (long c = 0; c < kc; ++c) {
                        const double *pr = panel + c * jb;
                        const double ai = ar[c];

                        for (long u = 0; u <= last; ++u)
                            cr[u] += ai * pr[u];
                    }
                }
            }
        }
    }
}
