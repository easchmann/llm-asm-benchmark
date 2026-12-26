/*
 * gemm -- C := alpha * A * B + beta * C
 *
 *   A : ni x nk, B : nk x nj, C : ni x nj, all row-major.
 *   C is updated in place; A, B and C never overlap; ni, nj, nk >= 1.
 *
 * The order of the floating point operations applied to any element of C is
 * exactly the one of the reference loop nest: the element is multiplied by
 * beta first, then the products alpha*A[i][k]*B[k][j] are added for
 * k = 0, 1, ..., nk-1 in increasing order of k.  The blocking below only
 * changes the traversal of the arrays, never the order in which the k-terms
 * are accumulated for an element of C.
 */

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The three matrices are disjoint by specification; local restrict
       pointers tell the compiler this, which enables vectorisation of the
       innermost loop and lets the row pointers live in registers. */
    double * const restrict Cp = C;
    const double * const restrict Ap = A;
    const double * const restrict Bp = B;

    /* Tile sizes; the loops are correct for any actual sizes. */
    const long KC = 64;    /* values of k per tile                             */
    const long NC = 256;   /* columns of C per tile (tile of B is KC*NC)       */

    long i, j, k;

    /* ------------------- C <- beta * C ------------------- */
    for (i = 0; i < ni; ++i) {
        double * restrict cr = Cp + i * nj;
        for (j = 0; j < nj; ++j)
            cr[j] *= beta;
    }

    /* ---------------- C <- C + alpha * A * B ------------- */
    for (long k0 = 0; k0 < nk; k0 += KC) {
        long kstop = k0 + KC;
        if (kstop > nk)
            kstop = nk;

        for (long j0 = 0; j0 < nj; j0 += NC) {
            long jstop = j0 + NC;
            if (jstop > nj)
                jstop = nj;

            /* Two rows of C are updated at a time so that a load of a row of
               B serves two rows of C. */
            for (i = 0; i + 1 < ni; i += 2) {
                double * restrict cr0 = Cp + i * nj;
                double * restrict cr1 = Cp + (i + 1) * nj;
                const double * restrict ar0 = Ap + i * nk;
                const double * restrict ar1 = Ap + (i + 1) * nk;

                for (k = k0; k < kstop; ++k) {
                    const double * restrict br = Bp + k * nj;
                    const double a0 = alpha * ar0[k];
                    const double a1 = alpha * ar1[k];

                    for (j = j0; j < jstop; ++j) {
                        const double b = br[j];
                        cr0[j] += a0 * b;
                        cr1[j] += a1 * b;
                    }
                }
            }

            if (i < ni) {           /* possible last (odd) row */
                double * restrict cr = Cp + i * nj;
                const double * restrict ar = Ap + i * nk;

                for (k = k0; k < kstop; ++k) {
                    const double * restrict br = Bp + k * nj;
                    const double a = alpha * ar[k];

                    for (j = j0; j < jstop; ++j)
                        cr[j] += a * br[j];
                }
            }
        }
    }
}
