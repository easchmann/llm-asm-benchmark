/*
 * mm2 :  D = alpha * A * B * C + beta * D
 *
 * All matrices are stored row-major: element (i, j) of a matrix with c
 * columns lives at position i*c + j.
 *
 *      A   : ni x nk          B   : nk x nj
 *      C   : nj x nl          D   : ni x nl
 *      tmp : ni x nj          scratch (it receives alpha * A * B)
 *
 * D is read and then overwritten; tmp is only used as workspace.
 * No two of the arrays overlap.  All sizes are >= 1.
 *
 * The computation is split into the two products
 *
 *      tmp = alpha * (A * B)         (ni x nk)(nk x nj)
 *      D   = beta * D + tmp * C      (ni x nj)(nj x nl)
 *
 * Both products are evaluated in small tiles, so that the inner loops walk
 * contiguous memory and keep their operands inside the L1 cache.
 *
 * Plain C11, no headers needed, no assembly, no intrinsics.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B,
         const double *C, double *D)
{
    /*
     * Tile sizes (in matrix elements).  The active working set of every
     * kernel below is a few KiB, well inside a typical 32 KiB L1 cache.
     */
    enum {
        TI = 8,     /* rows of A/tmp processed together               */
        TJ = 128,   /* columns of B/tmp processed together            */
        TK = 32,    /* j's of the second product processed together   */
        TL = 64     /* columns of C/D processed together              */
    };

    long i, j, k, l;

    /* ---------- D = beta * D ---------------------------------------- */
    if (beta != 1.0) {
        double *dr = D;
        for (i = 0; i < ni; ++i, dr += nl) {
            if (beta == 0.0) {
                for (l = 0; l < nl; ++l) dr[l] = 0.0;
            } else {
                for (l = 0; l < nl; ++l) dr[l] *= beta;
            }
        }
    }

    /* alpha == 0: the product contributes nothing, D already holds beta*D */
    if (alpha == 0.0) return;

    /* ---------- tmp = alpha * (A * B) -------------------------------- */
    {
        long ib, jb;

        for (ib = 0; ib < ni; ib += TI) {
            const long iend = (ib + TI < ni) ? ib + TI : ni;

            for (i = ib; i < iend; ++i) {
                double * restrict trow = tmp + i * nj;
                for (j = 0; j < nj; ++j) trow[j] = 0.0;
            }

            for (jb = 0; jb < nj; jb += TJ) {
                const long jend = (jb + TJ < nj) ? jb + TJ : nj;
                const long jlen = jend - jb;

                for (k = 0; k < nk; ++k) {
                    const double * restrict brow = B + k * nj + jb;

                    for (i = ib; i < iend; ++i) {
                        double * restrict trow = tmp + i * nj + jb;
                        const double a = alpha * A[i * nk + k];

                        for (j = 0; j < jlen; ++j) {
                            trow[j] += a * brow[j];
                        }
                    }
                }
            }
        }
    }

    /* ---------- D += tmp * C ---------------------------------------- */
    {
        long jr, lr;

        for (jr = 0; jr < nj; jr += TK) {
            const long jend = (jr + TK < nj) ? jr + TK : nj;

            for (lr = 0; lr < nl; lr += TL) {
                const long lend = (lr + TL < nl) ? lr + TL : nl;
                const long llen = lend - lr;

                for (i = 0; i < ni; ++i) {
                    double * restrict drow = D + i * nl + lr;
                    const double * restrict trow = tmp + i * nj;

                    for (j = jr; j < jend; ++j) {
                        const double t = trow[j];
                        const double * restrict crow = C + j * nl + lr;

                        for (l = 0; l < llen; ++l) {
                            drow[l] += t * crow[l];
                        }
                    }
                }
            }
        }
    }
}
