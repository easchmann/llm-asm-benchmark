/*
 * mm2:  D = alpha * (A * B * C) + beta * D
 *
 *   A   : ni x nk          B : nk x nj
 *   C   : nj x nl          D : ni x nl   (input / output)
 *   tmp : ni x nj          (scratch, contents irrelevant afterwards)
 *
 *   Row-major layout: element (i,j) of an r x c matrix is at base[i*c + j].
 *
 *   The work is split into
 *       tmp = alpha * (A * B)        (ni x nj)
 *       D   = tmp * C + beta * D     (ni x nl)
 *
 *   Both products use cache blocking: a tile of the output is kept in L1
 *   while the reduction dimension is streamed through it.  The reduction
 *   is unrolled by four, so each tile element is loaded/stored from memory
 *   only once for every four products.  The inner-most loops are plain
 *   contiguous loops that gcc can vectorize.  No header is required.
 */

#define I_BLK    64   /* rows of tmp / D processed together        */
#define J_BLK    32   /* columns of tmp per tile                   */
#define L_BLK    32   /* columns of D   per tile                   */
#define K_UNROLL 4    /* k-reduction unrolling (tmp = A*B)         */
#define J_UNROLL 4    /* j-reduction unrolling (D = tmp*C)         */

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /* The five arrays are guaranteed to be disjoint; local restrict
       copies let gcc skip its run-time alias checks. */
    double       *restrict T  = tmp;
    const double *restrict Ap = A;
    const double *restrict Bp = B;
    const double *restrict Cp = C;
    double       *restrict Dp = D;

    /* -----------------------------------------------------------------
     * tmp = alpha * (A * B)
     * ----------------------------------------------------------------- */
    for (long i0 = 0; i0 < ni; i0 += I_BLK)
    {
        long iend = i0 + I_BLK;
        if (iend > ni) iend = ni;

        for (long j0 = 0; j0 < nj; j0 += J_BLK)
        {
            long jj = j0 + J_BLK;
            if (jj > nj) jj = nj;
            jj -= j0;                      /* width of the tile       */

            /* zero the tmp tile that is about to be filled */
            for (long i = i0; i < iend; ++i)
            {
                double *trow = T + i * nj + j0;
                for (long j = 0; j < jj; ++j)
                    trow[j] = 0.0;
            }

            long k = 0;
            for (; k + K_UNROLL <= nk; k += K_UNROLL)
            {
                const double *b0 = Bp + (k + 0) * nj + j0;
                const double *b1 = Bp + (k + 1) * nj + j0;
                const double *b2 = Bp + (k + 2) * nj + j0;
                const double *b3 = Bp + (k + 3) * nj + j0;

                for (long i = i0; i < iend; ++i)
                {
                    const double *arow = Ap + i * nk + k;
                    double *trow = T + i * nj + j0;

                    double a0 = alpha * arow[0];
                    double a1 = alpha * arow[1];
                    double a2 = alpha * arow[2];
                    double a3 = alpha * arow[3];

                    for (long j = 0; j < jj; ++j)
                        trow[j] = trow[j] + a0 * b0[j] + a1 * b1[j]
                                          + a2 * b2[j] + a3 * b3[j];
                }
            }

            /* fewer than K_UNROLL remaining values of k */
            for (; k < nk; ++k)
            {
                const double *brow = Bp + k * nj + j0;

                for (long i = i0; i < iend; ++i)
                {
                    double a = alpha * Ap[i * nk + k];
                    double *trow = T + i * nj + j0;

                    for (long j = 0; j < jj; ++j)
                        trow[j] += a * brow[j];
                }
            }
        }
    }

    /* -----------------------------------------------------------------
     * D = tmp * C + beta * D
     * ----------------------------------------------------------------- */
    for (long i0 = 0; i0 < ni; i0 += I_BLK)
    {
        long iend = i0 + I_BLK;
        if (iend > ni) iend = ni;

        for (long l0 = 0; l0 < nl; l0 += L_BLK)
        {
            long ll = l0 + L_BLK;
            if (ll > nl) ll = nl;
            ll -= l0;                      /* width of the tile       */

            /* fold beta into the current D tile (exactly a no-op for 1) */
            if (beta != 1.0)
            {
                for (long i = i0; i < iend; ++i)
                {
                    double *drow = Dp + i * nl + l0;
                    for (long l = 0; l < ll; ++l)
                        drow[l] *= beta;
                }
            }

            long j = 0;
            for (; j + J_UNROLL <= nj; j += J_UNROLL)
            {
                const double *c0 = Cp + (j + 0) * nl + l0;
                const double *c1 = Cp + (j + 1) * nl + l0;
                const double *c2 = Cp + (j + 2) * nl + l0;
                const double *c3 = Cp + (j + 3) * nl + l0;

                for (long i = i0; i < iend; ++i)
                {
                    const double *trow = T + i * nj + j;
                    double t0 = trow[0];
                    double t1 = trow[1];
                    double t2 = trow[2];
                    double t3 = trow[3];
                    double *drow = Dp + i * nl + l0;

                    for (long l = 0; l < ll; ++l)
                        drow[l] = drow[l] + t0 * c0[l] + t1 * c1[l]
                                          + t2 * c2[l] + t3 * c3[l];
                }
            }

            /* fewer than J_UNROLL remaining values of j */
            for (; j < nj; ++j)
            {
                const double *crow = Cp + j * nl + l0;

                for (long i = i0; i < iend; ++i)
                {
                    double t = T[i * nj + j];
                    double *drow = Dp + i * nl + l0;

                    for (long l = 0; l < ll; ++l)
                        drow[l] += t * crow[l];
                }
            }
        }
    }
}
