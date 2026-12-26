/* mm2:  D = alpha * A * B * C + beta * D
 *
 *   A   : ni x nk      tmp : ni x nj  (scratch)
 *   B   : nk x nj      C   : nj x nl
 *   D   : ni x nl
 *   All matrices are row-major (element (i,j) at i*ncols + j) and all
 *   arrays are mutually disjoint.  Sizes are runtime values (all >= 1).
 *
 *   The computation is split into two matrix products:
 *
 *       tmp = alpha * A * B          (ni x nk) * (nk x nj)
 *       D   = tmp * C + beta * D     (ni x nj) * (nj x nl)
 *
 *   Both products are blocked so that the actively reused pieces of the
 *   operands stay in cache, and the tight inner loops are over
 *   contiguous memory, which lets gcc auto-vectorise them.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;

    /* No product to form: D := beta * D  (D is not read when beta == 0). */
    if (alpha == 0.0) {
        for (i = 0; i < ni; ++i) {
            double *dr = D + i * nl;
            if (beta == 0.0) {
                for (l = 0; l < nl; ++l) dr[l] = 0.0;
            } else if (beta != 1.0) {
                for (l = 0; l < nl; ++l) dr[l] *= beta;
            }
        }
        return;
    }

    /* -----------------------------------------------------------------
     *  tmp = alpha * A * B        (ikj order, blocked over rows and k)
     *
     *  A block of A rows is swept over B once for every k-block, so the
     *  k-block of B (kt rows, nj wide) is reused for several rows of tmp;
     *  each tmp row is built with nk passes over contiguous memory.
     * ----------------------------------------------------------------- */
    {
        long kt = 32768 / nj;          /* kt rows of B ≈ 256 KB */
        if (kt > 256) kt = 256;
        if (kt < 4)   kt = 4;
        const long it = 32;            /* rows of A per sweep over B */

        for (i = 0; i < ni; i += it) {
            long iend = i + it;
            if (iend > ni) iend = ni;

            /* zero the rows of tmp that are being formed */
            for (long ii = i; ii < iend; ++ii) {
                double * restrict tr = tmp + ii * nj;
                for (j = 0; j < nj; ++j) tr[j] = 0.0;
            }

            for (k = 0; k < nk; k += kt) {
                long kend = k + kt;
                if (kend > nk) kend = nk;

                for (long ii = i; ii < iend; ++ii) {
                    double * restrict tr = tmp + ii * nj;
                    const double *ar = A + ii * nk;

                    for (long kk = k; kk < kend; ++kk) {
                        const double * restrict br = B + kk * nj;
                        double a = alpha * ar[kk];

                        for (j = 0; j < nj; ++j) tr[j] += a * br[j];
                    }
                }
            }
        }
    }

    /* -----------------------------------------------------------------
     *  D = tmp * C + beta * D
     *
     *  A block of columns of D is touched for every row of C, so an
     *  (nj x lt) slab of C stays in cache while the (it x lt) block of D
     *  is updated by a sequence of rank-1 updates (inner loop: contiguous
     *  in both C and D).  beta is applied to the block before the updates.
     * ----------------------------------------------------------------- */
    {
        long lt = 32768 / nj;          /* slab of C ≈ 256 KB */
        if (lt > 256) lt = 256;
        if (lt < 8)   lt = 8;

        long it = 4096 / lt;           /* block of D ≈ 32 KB */
        if (it > 32) it = 32;
        if (it < 1)  it = 1;

        for (long l0 = 0; l0 < nl; l0 += lt) {
            long l1 = l0 + lt;
            if (l1 > nl) l1 = nl;
            const long lw = l1 - l0;

            for (long i0 = 0; i0 < ni; i0 += it) {
                long i1 = i0 + it;
                if (i1 > ni) i1 = ni;

                /* apply beta to this block of D */
                for (long ii = i0; ii < i1; ++ii) {
                    double *dr = D + ii * nl + l0;
                    if (beta == 0.0) {
                        for (l = 0; l < lw; ++l) dr[l] = 0.0;
                    } else if (beta != 1.0) {
                        for (l = 0; l < lw; ++l) dr[l] *= beta;
                    }
                }

                /* accumulate tmp * C over the full inner dimension */
                for (j = 0; j < nj; ++j) {
                    const double * restrict cr = C + j * nl + l0;

                    for (long ii = i0; ii < i1; ++ii) {
                        double * restrict dr = D + ii * nl + l0;
                        double t = tmp[ii * nj + j];

                        for (l = 0; l < lw; ++l) dr[l] += t * cr[l];
                    }
                }
            }
        }
    }
}
