/*
 *  trmm:  B := alpha * A^T * B
 *
 *  A is an m x m unit lower triangular matrix (row-major): the diagonal is
 *  implicitly 1 and only the strictly lower entries A[k][i] with k > i are
 *  used; every other entry of A is ignored.  B is an m x n matrix (row-major)
 *  and is overwritten with the result.  A and B do not overlap.
 *
 *  Element (i,j) of a matrix with c columns lives at index i*c + j.
 */

enum { TRMM_RBLOCK = 8,   /* rows of B handled at a time    */
       TRMM_CBLOCK = 64   /* columns of B handled at a time */
};

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    if (m <= 0 || n <= 0) {
        return;
    }

    /* alpha == 0: the result is the zero matrix (A and B need not be read).
     * 0.0 also covers -0.0. */
    if (alpha == 0.0) {
        unsigned long total = (unsigned long)m * (unsigned long)n;
        for (unsigned long t = 0; t < total; ++t) {
            B[t] = 0.0;
        }
        return;
    }

    /*
     *  The rows of B are produced one panel at a time:
     *
     *      (A^T B)[i][j] = B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j]
     *
     *  Because a panel's own rows are also sources for the rows above them,
     *  the panel is saved before being overwritten.  Rows below the panel are
     *  still untouched original data while the panel is computed, so rows of
     *  B are processed from top to bottom.  Terms are accumulated in order of
     *  increasing k and multiplied by alpha only at the very end.
     */
    double psrc[TRMM_RBLOCK * TRMM_CBLOCK];   /* saved source panel     */
    double pout[TRMM_RBLOCK * TRMM_CBLOCK];   /* accumulating output    */

    const unsigned long un = (unsigned long)n;
    const unsigned long um = (unsigned long)m;

    for (long i0 = 0; i0 < m; i0 += TRMM_RBLOCK) {
        long i1 = i0 + TRMM_RBLOCK;
        if (i1 > m) i1 = m;
        const long rb = i1 - i0;

        for (long j0 = 0; j0 < n; j0 += TRMM_CBLOCK) {
            long j1 = j0 + TRMM_CBLOCK;
            if (j1 > n) j1 = n;
            const long cb = j1 - j0;

            /* Save the panel and seed the output with the unit diagonal
             * contribution B[i][j]. */
            for (long r = 0; r < rb; ++r) {
                unsigned long base =
                    (unsigned long)(i0 + r) * un + (unsigned long)j0;
                double *S = psrc + (unsigned long)r * TRMM_CBLOCK;
                double *O = pout + (unsigned long)r * TRMM_CBLOCK;
                for (long j = 0; j < cb; ++j) {
                    const double v = B[base + (unsigned long)j];
                    S[j] = v;
                    O[j] = v;
                }
            }

            /* Contributions of source rows already inside the panel:
             * k = i0+kr with kr > ir, so k > i holds. */
            for (long kr = 1; kr < rb; ++kr) {
                const double *S  = psrc + (unsigned long)kr * TRMM_CBLOCK;
                const double *Ak = A + (unsigned long)(i0 + kr) * um + (unsigned long)i0;
                for (long ir = 0; ir < kr; ++ir) {
                    const double a = Ak[ir];
                    double *O = pout + (unsigned long)ir * TRMM_CBLOCK;
                    for (long j = 0; j < cb; ++j) {
                        O[j] += a * S[j];
                    }
                }
            }

            /* Contributions of source rows below the panel (still original):
             * k >= i1 > i, so again only strictly lower entries of A are used. */
            for (long k = i1; k < m; ++k) {
                const double *Bk = B + (unsigned long)k * un + (unsigned long)j0;
                const double *Ak = A + (unsigned long)k * um + (unsigned long)i0;
                for (long r = 0; r < rb; ++r) {
                    const double a = Ak[r];
                    double *O = pout + (unsigned long)r * TRMM_CBLOCK;
                    for (long j = 0; j < cb; ++j) {
                        O[j] += a * Bk[j];
                    }
                }
            }

            /* Scale by alpha and write the finished panel back into B. */
            for (long r = 0; r < rb; ++r) {
                unsigned long base =
                    (unsigned long)(i0 + r) * un + (unsigned long)j0;
                const double *O = pout + (unsigned long)r * TRMM_CBLOCK;
                for (long j = 0; j < cb; ++j) {
                    B[base + (unsigned long)j] = alpha * O[j];
                }
            }
        }
    }
}
