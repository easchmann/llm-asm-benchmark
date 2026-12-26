/* gemm():  C := alpha * A * B + beta * C
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
 */

/* Literal implementation of the reference loop nest; used for the leftover
 * strips of C.  Scales a row of C by beta and then accumulates the k terms
 * in order, exactly as specified.
 */
static void gemm_rect(long i0, long i1, long j0, long j1,
                      long nj, long nk,
                      double alpha, double beta,
                      double *restrict C,
                      const double *restrict A,
                      const double *restrict B)
{
    long i, j, k;

    for (i = i0; i < i1; ++i) {
        double *crow = C + i * nj;
        const double *arow = A + i * nk;

        for (j = j0; j < j1; ++j)
            crow[j] = beta * crow[j];

        for (k = 0; k < nk; ++k) {
            const double *brow = B + k * nj;
            double aik = alpha * arow[k];

            for (j = j0; j < j1; ++j)
                crow[j] += aik * brow[j];
        }
    }
}

/* Micro kernel: updates the 2 x 8 block of C at (c0/c1 rows, 8 columns).
 * The 16 block elements live in registers across the whole k loop, so the
 * row of C is read and written only once.  The accumulation over k is done
 * in increasing order, so the result matches the reference loop nest.
 */
static void micro_2x8(long nk, long ldb,
                      double alpha, double beta,
                      const double *restrict a0,
                      const double *restrict a1,
                      const double *restrict b,
                      double *restrict c0,
                      double *restrict c1)
{
    double acc0[8], acc1[8];
    long k;
    int j;

    for (j = 0; j < 8; ++j) {
        acc0[j] = beta * c0[j];
        acc1[j] = beta * c1[j];
    }

    for (k = 0; k < nk; ++k) {
        const double *bk = b + k * ldb;
        double a0k = alpha * a0[k];
        double a1k = alpha * a1[k];

        for (j = 0; j < 8; ++j) {
            double bj = bk[j];
            acc0[j] += a0k * bj;
            acc1[j] += a1k * bj;
        }
    }

    for (j = 0; j < 8; ++j) {
        c0[j] = acc0[j];
        c1[j] = acc1[j];
    }
}

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j, ic, iend;
    long ni2, nj8;
    long MC;

    if (alpha == 0.0) {
        for (i = 0; i < ni; ++i) {
            double *crow = C + i * nj;
            for (j = 0; j < nj; ++j)
                crow[j] = beta * crow[j];
        }
        return;
    }

    ni2 = ni & ~1L;      /* rows processed as rows pairs */
    nj8 = nj & ~7L;      /* columns processed as 8-column blocks */

    /* Number of rows of the A panel used in one sweep over the k loop;
     * keep the panel plus the 8 column B block of modest size. */
    MC = 64;
    if (nk > 1024) MC = 32;
    if (nk > 4096) MC = 8;
    MC &= ~1L;

    /* Main area, handled by the micro kernel.  The loop order keeps a
     * column block of B in cache while several row pairs are processed.
     */
    for (ic = 0; ic < ni2; ic += MC) {
        iend = ic + MC;
        if (iend > ni2) iend = ni2;

        for (j = 0; j < nj8; j += 8) {
            const double *bblk = B + j;
            double *cblk = C + j;

            for (i = ic; i < iend; i += 2) {
                micro_2x8(nk, nj, alpha, beta,
                          A + i * nk, A + (i + 1) * nk, bblk,
                          cblk + i * nj, cblk + (i + 1) * nj);
            }
        }
    }

    /* Remaining strips: last columns, then last rows. */
    if (ni2 < ni)
        gemm_rect(ni2, ni, 0, nj, nj, nk, alpha, beta, C, A, B);
    if (nj8 < nj && ni2 > 0)
        gemm_rect(0, ni2, nj8, nj, nj, nk, alpha, beta, C, A, B);
}
