/* ------------------------------------------------------------------------
 * mm2 :  tmp = alpha * (A * B)   ;   D = beta * D + tmp * C
 *
 * All matrices are row-major:
 *      A : ni x nk   B : nk x nj   tmp : ni x nj
 *      C : nj x nl   D : ni x nl   (D is read and written)
 *
 * tmp is treated as scratch space: it is produced by the first pass and
 * consumed by the second one.  D is updated starting from its incoming
 * values.
 * ---------------------------------------------------------------------- */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double * restrict tmp,
         const double * restrict A,
         const double * restrict B,
         const double * restrict C,
         double * restrict D)
{
    long i, j, k, l, i0, k0;
    long ib, kb, i_blk, k_blk;

    /* ------------------------------------------------------------------
     * 1st pass :  tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
     *
     * Rows of tmp are processed in blocks so that a block is revisited
     * from cache for every new k.  For a fixed k a whole row of B is
     * reused for the whole block of rows of tmp.  The inner loop runs
     * along the contiguous columns of B and tmp ("axpy"), which the
     * compiler vectorises well.
     * ------------------------------------------------------------------ */
    i_blk = 16384 / nj;                 /* rows of tmp per block        */
    if (i_blk > 32) i_blk = 32;
    if (i_blk < 1)  i_blk = 1;

    for (i0 = 0; i0 < ni; i0 += i_blk) {
        ib = ni - i0;
        if (ib > i_blk) ib = i_blk;

        /* k = 0 : initialise the rows of tmp (the product is started
           from zero, exactly as the reference formulation does).     */
        {
            const double * restrict br = B;
            const double * restrict ar = A + i0 * nk;

            for (i = 0; i < ib; ++i) {
                const double a = alpha * ar[i * nk];   /* alpha*A[i0+i][0] */
                double * restrict tr = tmp + (i0 + i) * nj;

                for (j = 0; j < nj; ++j)
                    tr[j] = a * br[j];
            }
        }

        /* k >= 1 : accumulate, summing k in increasing order. */
        for (k = 1; k < nk; ++k) {
            const double * restrict br = B + k * nj;
            const double * restrict ar = A + i0 * nk + k;

            for (i = 0; i < ib; ++i) {
                const double a = alpha * ar[i * nk];   /* alpha*A[i0+i][k] */
                double * restrict tr = tmp + (i0 + i) * nj;

                for (j = 0; j < nj; ++j)
                    tr[j] += a * br[j];
            }
        }
    }

    /* ------------------------------------------------------------------
     * 2nd pass :  D(i,l) = beta * D(i,l) + sum_k tmp(i,k) * C(k,l)
     *
     * A panel of rows of C and a block of rows of D stay in cache, and
     * for every row of D the row is kept hot while the k accumulator is
     * marched through the panel of C.  k is again summed in increasing
     * order so the accumulation reproduces the reference arithmetic.
     * ------------------------------------------------------------------ */
    k_blk = 32768 / nl;                 /* rows of C per panel          */
    if (k_blk > nj) k_blk = nj;
    if (k_blk < 1)  k_blk = 1;

    i_blk = 8192 / nl;                  /* rows of D per block          */
    if (i_blk > 16) i_blk = 16;
    if (i_blk < 1)  i_blk = 1;

    for (k0 = 0; k0 < nj; k0 += k_blk) {
        kb = nj - k0;
        if (kb > k_blk) kb = k_blk;

        for (i0 = 0; i0 < ni; i0 += i_blk) {
            ib = ni - i0;
            if (ib > i_blk) ib = i_blk;

            for (i = 0; i < ib; ++i) {
                double * restrict dr = D + (i0 + i) * nl;
                const double * restrict tr = tmp + (i0 + i) * nj + k0;

                /* beta scaling happens exactly once per row of D. */
                if (k0 == 0) {
                    for (l = 0; l < nl; ++l)
                        dr[l] *= beta;
                }

                for (k = 0; k < kb; ++k) {
                    const double d = tr[k];
                    const double * restrict cr = C + (k0 + k) * nl;

                    for (l = 0; l < nl; ++l)
                        dr[l] += d * cr[l];
                }
            }
        }
    }
}
