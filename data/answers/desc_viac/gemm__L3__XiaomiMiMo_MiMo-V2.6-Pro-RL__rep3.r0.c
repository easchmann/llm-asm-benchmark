/*
 * gemm:  C := alpha * A * B + beta * C
 *
 * A : ni x nk,  B : nk x nj,  C : ni x nj,  all stored row-major:
 * element (i, j) of a matrix with c columns lives at index i*c + j.
 * C is both input and output, the arrays do not overlap.
 *
 * Implementation notes
 * --------------------
 * The product is evaluated in i-k-j order, so the innermost loop streams
 * a row of B and a row of C contiguously; gcc auto-vectorises that loop
 * (no intrinsics / inline asm are used).
 *
 * The output is processed in small RB x JB tiles.  While a tile is being
 * updated, its RB rows of C plus the used row segment of B fit in L1, so
 * the hot data is reused across the whole sweep over the k dimension.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* Row / column sizes of a tile of the output. */
    enum { RB = 8, JB = 128 };

    /* Local aliases.  The caller guarantees that the three arrays are
       disjunct; telling the compiler this enables good code for the
       inner loop. */
    double *restrict Cb = C;
    const double *restrict Ab = A;
    const double *restrict Bb = B;

    /* ------------------------------------------------------------ *
     * C := beta * C                                                 *
     *                                                               *
     * This is done before the product is accumulated, and in a      *
     * separate pass: for beta == 0 C is never read (so that NaN/Inf  *
     * values stored in C cannot poison the result), for beta == 1    *
     * there is nothing to do at all.                                 *
     * ------------------------------------------------------------ */
    if (beta == 0.0) {
        for (long p = 0; p < ni * nj; ++p) {
            Cb[p] = 0.0;
        }
    } else if (beta != 1.0) {
        for (long p = 0; p < ni * nj; ++p) {
            Cb[p] *= beta;
        }
    }

    /* alpha == 0 : the product is not referenced at all. */
    if (alpha == 0.0) {
        return;
    }

    /* ------------------------------------------------------------ *
     * C += alpha * A * B                                            *
     * ------------------------------------------------------------ */
    for (long i0 = 0; i0 < ni; i0 += RB) {
        long rb = ni - i0;                 /* rows in this tile     */
        if (rb > RB) {
            rb = RB;
        }

        for (long j0 = 0; j0 < nj; j0 += JB) {
            long jb = nj - j0;             /* columns in this tile  */
            if (jb > JB) {
                jb = JB;
            }

            /* C tile [i0, i0+rb) x [j0, j0+jb) is hot in cache while
               the whole range 0..nk-1 is traversed. */
            for (long k = 0; k < nk; ++k) {

                const double *restrict brow = Bb + k * nj + j0;

                for (long r = 0; r < rb; ++r) {
                    const double a = alpha * Ab[(i0 + r) * nk + k];
                    double *restrict crow = Cb + (i0 + r) * nj + j0;

                    for (long j = 0; j < jb; ++j) {
                        crow[j] += a * brow[j];
                    }
                }
            }
        }
    }
}
