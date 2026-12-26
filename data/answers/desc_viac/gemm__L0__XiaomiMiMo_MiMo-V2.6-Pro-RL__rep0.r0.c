/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Computes   C = beta * C + alpha * A * B
 * with A (ni x nk), B (nk x nj) and C (ni x nj) stored row-major.
 *
 * The three blocking loops below are ordered over k0, j0, i0.  For every
 * element of C the products A[i][k]*B[k][j] are therefore added to it in
 * the order k = 0, 1, ..., nk-1, i.e. exactly in the same order (and hence
 * with exactly the same rounding) as in the reference triple loop.  The
 * multiplication with beta is performed before the first update of the
 * element, again as in the reference, so the result is identical.
 */

#define MC   8      /* rows    of the C tile                            */
#define NC   256    /* columns of the C tile                            */
#define KC   64     /* multiplies of k per cache block                  */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* local restrict pointers: the three arrays never overlap */
    double       * restrict Cm = C;
    const double * restrict Am = A;
    const double * restrict Bm = B;

    long i0, j0, k0, i, j, k, ib, jb, kb;

    /* ---- C = beta * C ------------------------------------------- */
    if (beta != 1.0) {
        for (i = 0; i < ni; i++) {
            double *cm = Cm + i * nj;
            for (j = 0; j < nj; j++)
                cm[j] *= beta;
        }
    }

    /* ---- C += alpha * A * B ------------------------------------- */
    for (k0 = 0; k0 < nk; k0 += KC) {
        kb = nk - k0;
        if (kb > KC) kb = KC;

        for (j0 = 0; j0 < nj; j0 += NC) {
            jb = nj - j0;
            if (jb > NC) jb = NC;

            for (i0 = 0; i0 < ni; i0 += MC) {
                ib = ni - i0;
                if (ib > MC) ib = MC;

                for (k = 0; k < kb; k++) {
                    const double *brow = Bm + (k0 + k) * nj + j0;
                    const double *acol = Am + i0 * nk + (k0 + k);

                    for (i = 0; i < ib; i++) {
                        /* (alpha * A[i][k]) computed exactly like the
                           reference expression alpha * A[...] * B[...]  */
                        double av = alpha * acol[i * nk];
                        double *cm = Cm + (i0 + i) * nj + j0;

                        /* contiguous in j -> vectorized by the compiler */
                        for (j = 0; j < jb; j++)
                            cm[j] += av * brow[j];
                    }
                }
            }
        }
    }
}
