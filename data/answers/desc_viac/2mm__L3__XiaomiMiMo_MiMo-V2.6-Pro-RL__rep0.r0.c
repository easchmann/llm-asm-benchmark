/*
 * mm2.c
 *
 *   D <- beta * D + (alpha * (A * B)) * C
 *
 * A   : ni x nk        row-major
 * B   : nk x nj        row-major
 * C   : nj x nl        row-major
 * D   : ni x nl        row-major (input and output)
 * tmp : ni x nj        row-major (scratch, contents not required at exit)
 *
 * No two arrays overlap.  All sizes are >= 1.
 *
 * Strategy
 * --------
 * Phase 1: tmp = alpha * (A*B)
 *          The i-loop is blocked by IB rows.  For fixed k, row k of B is
 *          streamed once and updates IB rows of tmp, so the row of B is
 *          reused from cache instead of being re-read for every row of A.
 *          The very first term of the accumulation is written rather than
 *          added, which avoids a separate zeroing pass over tmp.
 *
 * Phase 2: D = beta * D + tmp * C
 *          Same blocking over i: for fixed k, row k of C is streamed once
 *          and applied to IB rows of D (weighted by tmp[i][k]), keeping the
 *          working set in cache.
 *
 * Everything is plain C11; the inner loops are simple contiguous
 * triple-loop nests that a compiler can vectorise where legal.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B,
         const double *C, double *D)
{
    const long IB = 16;              /* row blocking factor */
    long i, j, k, i0, i1;

    /* ----------------------------------------------------------------
     * 1) tmp = alpha * (A * B)
     * ---------------------------------------------------------------- */
    for (i0 = 0; i0 < ni; i0 += IB) {

        i1 = i0 + IB;
        if (i1 > ni) i1 = ni;

        /* k = 0 : start the block of tmp rows with A[i][0] * B[0][:] */
        for (i = i0; i < i1; ++i) {
            const double a = A[i * nk];
            double *tr = tmp + i * nj;
            for (j = 0; j < nj; ++j)
                tr[j] = a * B[j];
        }

        /* k = 1 .. nk-1 : accumulate A[i][k] * B[k][:] */
        for (k = 1; k < nk; ++k) {
            const double *br = B + k * nj;
            for (i = i0; i < i1; ++i) {
                const double a = A[i * nk + k];
                double *tr = tmp + i * nj;
                for (j = 0; j < nj; ++j)
                    tr[j] += a * br[j];
            }
        }

        /* scale the block by alpha */
        if (alpha != 1.0) {
            for (i = i0; i < i1; ++i) {
                double *tr = tmp + i * nj;
                for (j = 0; j < nj; ++j)
                    tr[j] *= alpha;
            }
        }
    }

    /* ----------------------------------------------------------------
     * 2) D = beta * D + tmp * C
     * ---------------------------------------------------------------- */
    for (i0 = 0; i0 < ni; i0 += IB) {

        i1 = i0 + IB;
        if (i1 > ni) i1 = ni;

        /* scale the block of D rows by beta */
        if (beta != 1.0) {
            for (i = i0; i < i1; ++i) {
                double *dr = D + i * nl;
                for (j = 0; j < nl; ++j)
                    dr[j] *= beta;
            }
        }

        /* D[i][:] += tmp[i][k] * C[k][:]  for every k in the block */
        for (k = 0; k < nj; ++k) {
            const double *cr = C + k * nl;
            for (i = i0; i < i1; ++i) {
                const double t = tmp[i * nj + k];
                double *dr = D + i * nl;
                for (j = 0; j < nl; ++j)
                    dr[j] += t * cr[j];
            }
        }
    }
}
