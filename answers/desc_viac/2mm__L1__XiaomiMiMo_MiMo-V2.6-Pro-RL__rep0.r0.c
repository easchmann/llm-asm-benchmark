/*
 * mm2 -- chained matrix multiplication
 *
 *   tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)      A: ni x nk,  B: nk x nj,
 *                                                 tmp: ni x nj
 *   D(i,j)   = beta  * D(i,j)
 *            + sum_k tmp(i,k) * C(k,j)            C: nj x nl,  D: ni x nl
 *
 * Storage is row-major: element (r, c) of a matrix with `cols` columns is at
 * index r * cols + c.  The five buffers are disjoint; `tmp` is scratch space
 * and its final contents are irrelevant.  The sums are accumulated over the
 * shared index in increasing order, as in the mathematical definition.
 *
 * Loop tiling: a tile of KBLK rows/columns of the shared matrix together with
 * IBLK rows of the result stays hot in cache, so each row of B and of C is
 * streamed from memory about ni/IBLK times instead of once per row of the
 * result.  No SIMD intrinsics or inline assembly are used; the vectorisation
 * is left to the compiler's auto-vectoriser.
 */

/* Tiling parameters: result rows updated together and shared-index tile. */
enum { IBLK = 16, KBLK = 32 };

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A,
         const double *B,
         const double *C,
         double *D)
{
    /* The caller guarantees that the buffers do not overlap. */
    double * restrict T = tmp;
    double * restrict O = D;
    const double * restrict Am = A;
    const double * restrict Bm = B;
    const double * restrict Cm = C;

    long i, j, k;
    long i0, k0, iend, kend;

    /* ------------------------------------------------------------------
     *  tmp = alpha * (A * B)
     * ------------------------------------------------------------------ */

    /* Zero the accumulator. */
    for (i = 0; i < ni; ++i) {
        double *trow = T + i * nj;
        for (j = 0; j < nj; ++j)
            trow[j] = 0.0;
    }

    /* Accumulate A*B over tiles of the shared index k (ascending order). */
    for (i0 = 0; i0 < ni; i0 += IBLK) {
        iend = (i0 + IBLK < ni) ? i0 + IBLK : ni;

        for (k0 = 0; k0 < nk; k0 += KBLK) {
            kend = (k0 + KBLK < nk) ? k0 + KBLK : nk;

            for (i = i0; i < iend; ++i) {
                double *trow = T + i * nj;
                const double *arow = Am + i * nk;

                for (k = k0; k < kend; ++k) {
                    const double a = arow[k];
                    const double *brow = Bm + k * nj;

                    for (j = 0; j < nj; ++j)
                        trow[j] += a * brow[j];
                }
            }
        }
    }

    /* Scale by alpha: tmp(i,j) = alpha * sum_k A(i,k) * B(k,j). */
    for (i = 0; i < ni; ++i) {
        double *trow = T + i * nj;
        for (j = 0; j < nj; ++j)
            trow[j] *= alpha;
    }

    /* ------------------------------------------------------------------
     *  D = beta * D + tmp * C
     * ------------------------------------------------------------------ */

    /* Fold beta into the previous contents of D. */
    for (i = 0; i < ni; ++i) {
        double *orow = O + i * nl;
        for (j = 0; j < nl; ++j)
            orow[j] *= beta;
    }

    /* Accumulate tmp * C, again over ascending values of the shared index. */
    for (i0 = 0; i0 < ni; i0 += IBLK) {
        iend = (i0 + IBLK < ni) ? i0 + IBLK : ni;

        for (k0 = 0; k0 < nj; k0 += KBLK) {
            kend = (k0 + KBLK < nj) ? k0 + KBLK : nj;

            for (i = i0; i < iend; ++i) {
                double *orow = O + i * nl;
                const double *trow = T + i * nj;

                for (k = k0; k < kend; ++k) {
                    const double t = trow[k];
                    const double *crow = Cm + k * nl;

                    for (j = 0; j < nl; ++j)
                        orow[j] += t * crow[j];
                }
            }
        }
    }
}
