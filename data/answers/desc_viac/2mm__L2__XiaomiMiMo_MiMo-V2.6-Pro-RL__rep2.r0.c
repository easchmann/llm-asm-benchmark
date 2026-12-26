/*  mm2 :  D = alpha * A * B * C + beta * D
 *
 *  A   : ni x nk      B : nk x nj      C : nj x nl      D : ni x nl (in/out)
 *  tmp : ni x nj scratch (contents are not required afterwards)
 *
 *  All arrays are stored row-major; element (i,j) of a matrix with c columns
 *  lives at index i*c + j.  The product is evaluated in two steps
 *
 *      T = alpha * (A * B)          (kept in tmp)
 *      D = beta  * D + T * C
 *
 *  Both steps use blocked loops so that the active tile stays in L1 and so
 *  that the innermost loops walk contiguous memory (auto-vectorisation
 *  friendly).  No library calls, no intrinsics, no inline assembly.
 */

enum {
    MIB = 16,   /* i-blocking factor                           */
    MJB = 128,  /* j-blocking factor of the first product      */
    MLB = 128   /* l-blocking factor of the second product     */
};

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;
    long i0, j0, l0, ib, jb, lb;
    const int a_is_one = (alpha == 1.0);

    /* alpha == 0 : D <- beta * D (no arithmetic on A,B,C is performed) */
    if (alpha == 0.0) {
        for (i = 0; i < ni; ++i) {
            double *Dr = D + i * nl;
            if (beta == 0.0) {
                for (l = 0; l < nl; ++l) Dr[l] = 0.0;
            } else if (beta != 1.0) {
                for (l = 0; l < nl; ++l) Dr[l] = beta * Dr[l];
            }
        }
        return;
    }

    /* ------------------------------------------------------------------
     * Phase 1 :  tmp = alpha * (A * B)        (ni x nk  *  nk x nj)
     *
     * Outer product form: for a fixed k the row B[k][*] is accumulated into
     * a tile of tmp scaling with A[i][k].  Inner loop is contiguous in B and
     * in tmp and runs over jb elements, so it vectorises.
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < ni; i0 += MIB) {
        ib = ni - i0;
        if (ib > MIB) ib = MIB;

        for (i = i0; i < i0 + ib; ++i) {          /* clear the i-tile rows */
            double *R = tmp + i * nj;
            for (j = 0; j < nj; ++j) R[j] = 0.0;
        }

        for (j0 = 0; j0 < nj; j0 += MJB) {
            jb = nj - j0;
            if (jb > MJB) jb = MJB;

            for (k = 0; k < nk; ++k) {
                const double *Bk = B + k * nj + j0;

                for (i = i0; i < i0 + ib; ++i) {
                    double a = A[i * nk + k];
                    double *R = tmp + i * nj + j0;

                    if (!a_is_one) a *= alpha;

                    for (j = 0; j < jb; ++j) R[j] += a * Bk[j];
                }
            }
        }
    }

    /* ------------------------------------------------------------------
     * Phase 2 :  D = beta * D + tmp * C       (ni x nj  *  nj x nl)
     *
     * Same outer-product form: a fixed row C[j][*] scaled with tmp[i][j]
     * is accumulated into the (i,* ) row of D.  Contiguous inner loops in
     * both C and D.
     * ------------------------------------------------------------------ */
    for (i0 = 0; i0 < ni; i0 += MIB) {
        ib = ni - i0;
        if (ib > MIB) ib = MIB;

        for (l0 = 0; l0 < nl; l0 += MLB) {
            lb = nl - l0;
            if (lb > MLB) lb = MLB;

            /* apply beta to the D tile first (beta == 0 overwrites) */
            for (i = i0; i < i0 + ib; ++i) {
                double *Dr = D + i * nl + l0;

                if (beta == 0.0) {
                    for (l = 0; l < lb; ++l) Dr[l] = 0.0;
                } else if (beta != 1.0) {
                    for (l = 0; l < lb; ++l) Dr[l] = beta * Dr[l];
                }
            }

            for (j = 0; j < nj; ++j) {
                const double *Cr = C + j * nl + l0;

                for (i = i0; i < i0 + ib; ++i) {
                    const double t = tmp[i * nj + j];
                    double *Dr = D + i * nl + l0;

                    for (l = 0; l < lb; ++l) Dr[l] += t * Cr[l];
                }
            }
        }
    }
}
