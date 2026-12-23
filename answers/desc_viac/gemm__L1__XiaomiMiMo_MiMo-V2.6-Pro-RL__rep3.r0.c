/*
 * gemm.c
 *
 *   C <- beta * C + alpha * A * B
 *
 *   A is an ni x nk matrix, B is an nk x nj matrix and C is an ni x nj
 *   matrix, all stored row-major (element (i,j) of a matrix with c
 *   columns is at index i*c + j).  C is both input and output; the three
 *   buffers never overlap; ni, nj and nk are at least 1.
 *
 *   For every element (i,j) of C the reference loop nest performs
 *
 *      t = beta * C[i][j];
 *      for (k = 0; k < nk; ++k)
 *          t += (alpha * A[i][k]) * B[k][j];
 *
 *   i.e. products are accumulated in increasing order of k and they are
 *   added to the value beta*C[i][j].  The implementation below keeps
 *   exactly that sequence of floating point operations for every element
 *   of C (the scaling by beta is done before the additions, and the
 *   additions are always done in increasing order of k), so the tiling
 *   used below is a pure optimisation and cannot change the result.
 *
 *   No standard library header is needed.
 */

/* Tile sizes (performance hints only).
 *
 *   GEMM_RB x GEMM_CB  doubles of C are worked on at once  -> L1
 *   GEMM_KB x GEMM_CB  doubles of B feed one such tile     -> L2
 */
#define GEMM_RB  8      /* rows of C handled together                */
#define GEMM_CB 128     /* columns per tile of C and of B            */
#define GEMM_KB 128     /* values of k per tile of B                 */

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long ii, jj, kk;
    long i, j, k;

    /* ---- C <- beta * C ---------------------------------------------- *
     * 1.0*x == x exactly (also for +-0.0, infinities and NaNs), so the
     * pass may be skipped when beta is 1.                                  */
    if (beta != 1.0) {
        for (i = 0; i < ni; ++i) {
            double *Ci = C + i * nj;
            for (j = 0; j < nj; ++j) {
                Ci[j] *= beta;
            }
        }
    }

    /* ---- C <- C + alpha * A * B -------------------------------------- */
    for (ii = 0; ii < ni; ii += GEMM_RB) {
        long i_end = (ii + GEMM_RB < ni) ? ii + GEMM_RB : ni;

        for (jj = 0; jj < nj; jj += GEMM_CB) {
            long j_end = (jj + GEMM_CB < nj) ? jj + GEMM_CB : nj;
            long nb = j_end - jj;          /* width of the current tile */

            for (kk = 0; kk < nk; kk += GEMM_KB) {
                long k_end = (kk + GEMM_KB < nk) ? kk + GEMM_KB : nk;

                for (k = kk; k < k_end; ++k) {
                    /* One row of B, shared by all rows of the tile.  The
                     * buffers may not alias (see the contract above), the
                     * restrict qualifiers let the compiler vectorise the
                     * inner loop without anti-aliasing workarounds.       */
                    const double *restrict Bk = B + k * nj + jj;

                    for (i = ii; i < i_end; ++i) {
                        double a = alpha * A[i * nk + k];
                        double *restrict Ci = C + i * nj + jj;

                        for (j = 0; j < nb; ++j) {
                            /* (alpha * A[i][k]) * B[k][j], added in
                             * increasing order of k to C[i][j].          */
                            Ci[j] += a * Bk[j];
                        }
                    }
                }
            }
        }
    }
}
