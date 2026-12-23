/*
 *  gemm:  C <- beta * C + alpha * A * B
 *
 *  A : ni x nk,  B : nk x nj,  C : ni x nj   (all row-major)
 *  C is both input and output; the three arrays never overlap.
 *
 *  Every element C[i][j] is accumulated over k in the order
 *  k = 0, 1, ..., nk-1, exactly as specified.
 *
 *  Pure C11, no headers, no intrinsics, no inline assembly;
 *  the vectorisation is done by the compiler.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Local restrict copies: the caller guarantees that the three
       matrices do not overlap, which lets the compiler vectorise the
       inner loop without alias checks.                             */
    double       * restrict Cw = C;
    const double * restrict Ap = A;
    const double * restrict Bp = B;

    /* Cache blocking.
       The B panel KB x JB  = 64 x 256 doubles = 128 KiB  is kept in L2,
       the C tile  IB x JB  = 16 x 256 doubles =  32 KiB  stays near L1. */
    const long IB = 16;   /* rows of C processed together  */
    const long JB = 256;  /* columns of C processed together */
    const long KB = 64;   /* inner dimension tile           */

    long i, j, k, ii, jj, kk;

    /* ------------------------------------------------------------------
     *  1.  C <- beta * C
     * ------------------------------------------------------------------ */
    for (i = 0; i < ni; ++i) {
        double *ci = Cw + i * nj;
        for (j = 0; j < nj; ++j) {
            ci[j] = beta * ci[j];
        }
    }

    /* ------------------------------------------------------------------
     *  2.  C <- C + alpha * A * B
     *
     *  The k loop only ever moves forward, so each C[i][j] is updated in
     *  the order k = 0 ... nk-1, independently of the blocking.
     * ------------------------------------------------------------------ */
    for (ii = 0; ii < ni; ii += IB) {
        long iEnd = ii + IB;  if (iEnd > ni) iEnd = ni;

        for (jj = 0; jj < nj; jj += JB) {
            long jEnd = jj + JB;  if (jEnd > nj) jEnd = nj;
            long jLen = jEnd - jj;

            for (kk = 0; kk < nk; kk += KB) {
                long kEnd = kk + KB;  if (kEnd > nk) kEnd = nk;

                for (i = ii; i < iEnd; ++i) {
                    double       *ci = Cw + i * nj + jj;
                    const double *ai = Ap + i * nk;

                    for (k = kk; k < kEnd; ++k) {
                        double a = alpha * ai[k];
                        const double *bk = Bp + k * nj + jj;

                        for (j = 0; j < jLen; ++j) {
                            ci[j] += a * bk[j];
                        }
                    }
                }
            }
        }
    }
}
