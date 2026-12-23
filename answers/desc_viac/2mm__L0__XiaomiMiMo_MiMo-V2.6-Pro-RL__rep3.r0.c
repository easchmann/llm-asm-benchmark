/* mm2: D = beta * D + (alpha * A * B) * C,  all matrices row-major.
 * tmp (ni x nj) is scratch space.  The summation order over k of the
 * reference implementation is preserved exactly (k increases), while the
 * loops are blocked so that the panels of tmp/D stay in L1 and every row
 * of B (resp. C) is streamed once per row block of A (resp. tmp).
 * The innermost loops are contiguous and vectorise automatically.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    /* Local restricted pointers: the arrays do not overlap, so this lets the
       compiler prove that the inner loops do not alias. */
    double       *restrict T = tmp;
    double       *restrict Dd = D;
    const double *restrict Aa = A;
    const double *restrict Bb = B;
    const double *restrict Cc = C;

    const long MC = 16;   /* row block (i)   */
    const long NC = 128;  /* column block (j) */

    /* ------------------------------------------------------------------ */
    /* Phase 1:  tmp = alpha * A * B                                       */
    /* ------------------------------------------------------------------ */
    for (long i0 = 0; i0 < ni; i0 += MC) {
        long i1 = i0 + MC;
        if (i1 > ni) i1 = ni;

        /* clear the rows of tmp that this block will fill */
        for (long i = i0; i < i1; i++) {
            double *tr = T + i * nj;
            for (long j = 0; j < nj; j++)
                tr[j] = 0.0;
        }

        for (long j0 = 0; j0 < nj; j0 += NC) {
            long j1 = j0 + NC;
            if (j1 > nj) j1 = nj;
            const long jb = j1 - j0;

            for (long k = 0; k < nk; k++) {
                const double *bk = Bb + k * nj + j0;   /* row k of B */

                for (long i = i0; i < i1; i++) {
                    const double a = alpha * Aa[i * nk + k];
                    double *tr = T + i * nj + j0;

                    for (long j = 0; j < jb; j++)
                        tr[j] += a * bk[j];
                }
            }
        }
    }

    /* ------------------------------------------------------------------ */
    /* Phase 2:  D = beta * D + tmp * C                                    */
    /* ------------------------------------------------------------------ */
    for (long i0 = 0; i0 < ni; i0 += MC) {
        long i1 = i0 + MC;
        if (i1 > ni) i1 = ni;

        for (long j0 = 0; j0 < nl; j0 += NC) {
            long j1 = j0 + NC;
            if (j1 > nl) j1 = nl;
            const long jb = j1 - j0;

            /* scale the contribution of the incoming D */
            for (long i = i0; i < i1; i++) {
                double *dr = Dd + i * nl + j0;
                for (long j = 0; j < jb; j++)
                    dr[j] *= beta;
            }

            /* accumulate tmp * C, row-of-C segment reused for every i */
            for (long k = 0; k < nj; k++) {
                const double *ck = Cc + k * nl + j0;

                for (long i = i0; i < i1; i++) {
                    const double tv = T[i * nj + k];
                    double *dr = Dd + i * nl + j0;

                    for (long j = 0; j < jb; j++)
                        dr[j] += tv * ck[j];
                }
            }
        }
    }
}
