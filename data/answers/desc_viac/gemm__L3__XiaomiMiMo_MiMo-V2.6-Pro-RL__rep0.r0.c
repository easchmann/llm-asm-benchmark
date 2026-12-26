/* ------------------------------------------------------------------
 *  void gemm(long ni, long nj, long nk,
 *            double alpha, double beta,
 *            double *C, const double *A, const double *B)
 *
 *      C := alpha * A * B + beta * C
 *
 *  A : ni x nk,  B : nk x nj,  C : ni x nj,  all stored row-major.
 *  Element (i,j) of a matrix with "c" columns sits at index i*c + j.
 *  C is read and written, A and B are read only, none of the three
 *  arrays overlap.
 * ------------------------------------------------------------------ */

/* cache blocking:  i-block MC,  k-block KC,  j-block NC
 *  working set of one (ii,kk,jj) block:
 *     A tile MC*KC,  B tile KC*NC,  C tile MC*NC  -> ~192 KiB
 */
enum { MC = 32, KC = 128, NC = 128 };

/* ------------------------------------------------------------------
 *  micro kernel: 2 rows x 4 columns
 *      c0[0..3] += alpha * (sum_k a0[k] * b[k][0..3])
 *      c1[0..3] += alpha * (sum_k a1[k] * b[k][0..3])
 *  Eight independent accumulators stay in registers while "k" runs.
 * ------------------------------------------------------------------ */
static void micro_2x4(long kn, long bstep,
                      const double * restrict a0,
                      const double * restrict a1,
                      const double * restrict b,
                      double * restrict c0,
                      double * restrict c1,
                      double alpha)
{
    double s00 = 0.0, s01 = 0.0, s02 = 0.0, s03 = 0.0;
    double s10 = 0.0, s11 = 0.0, s12 = 0.0, s13 = 0.0;
    const double *bp = b;

    for (long k = 0; k < kn; ++k, bp += bstep) {
        const double av0 = a0[k];
        const double av1 = a1[k];
        const double b0 = bp[0], b1 = bp[1], b2 = bp[2], b3 = bp[3];

        s00 += av0 * b0;  s01 += av0 * b1;  s02 += av0 * b2;  s03 += av0 * b3;
        s10 += av1 * b0;  s11 += av1 * b1;  s12 += av1 * b2;  s13 += av1 * b3;
    }

    c0[0] += alpha * s00;  c0[1] += alpha * s01;
    c0[2] += alpha * s02;  c0[3] += alpha * s03;

    c1[0] += alpha * s10;  c1[1] += alpha * s11;
    c1[2] += alpha * s12;  c1[3] += alpha * s13;
}

/* ------------------------------------------------------------------
 *  micro kernel: 1 row x 4 columns
 * ------------------------------------------------------------------ */
static void micro_1x4(long kn, long bstep,
                      const double * restrict a,
                      const double * restrict b,
                      double * restrict c,
                      double alpha)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    const double *bp = b;

    for (long k = 0; k < kn; ++k, bp += bstep) {
        const double av = a[k];
        s0 += av * bp[0];
        s1 += av * bp[1];
        s2 += av * bp[2];
        s3 += av * bp[3];
    }

    c[0] += alpha * s0;
    c[1] += alpha * s1;
    c[2] += alpha * s2;
    c[3] += alpha * s3;
}

/* ------------------------------------------------------------------
 *  generic micro kernel for edge blocks (rows < 2 or columns < 4)
 * ------------------------------------------------------------------ */
static void micro_tail(long rows, long cols, long kn, long bstep,
                       const double * restrict a, long astep,
                       const double * restrict b,
                       double * restrict c, long cstep,
                       double alpha)
{
    for (long i = 0; i < rows; ++i) {
        const double *ai = a + i * astep;
        double       *ci = c + i * cstep;

        for (long j = 0; j < cols; ++j) {
            const double *bp = b + j;
            double s = 0.0;

            for (long k = 0; k < kn; ++k, bp += bstep)
                s += ai[k] * *bp;

            ci[j] += alpha * s;
        }
    }
}

/* ------------------------------------------------------------------ */
void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* ---- C := beta * C ---------------------------------------- */
    {
        double *cp   = C;
        double *cend = C + ni * nj;

        if (beta == 0.0) {
            while (cp != cend) { *cp = 0.0; ++cp; }
        } else if (beta != 1.0) {
            while (cp != cend) { *cp *= beta; ++cp; }
        }
    }

    if (alpha == 0.0)
        return;

    /* ---- blocked accumulation of alpha * A * B into C ---------- *
     * loop order ii -> kk -> jj keeps a A tile in cache while the
     * B tiles are streamed, and a whole B tile in cache while rows
     * of A/C are processed.                                       */
    for (long ii = 0; ii < ni; ii += MC) {
        const long iend = (ii + MC < ni) ? ii + MC : ni;

        for (long kk = 0; kk < nk; kk += KC) {
            const long        kend = (kk + KC < nk) ? kk + KC : nk;
            const long        kn   = kend - kk;
            const double     *brow = B + kk * nj;

            for (long jj = 0; jj < nj; jj += NC) {
                const long jend = (jj + NC < nj) ? jj + NC : nj;

                long i = ii;

                /* two rows of C at a time */
                for (; i + 1 < iend; i += 2) {
                    const double *a0 = A + i * nk + kk;
                    const double *a1 = a0 + nk;
                    double       *c0 = C + i * nj;
                    double       *c1 = c0 + nj;

                    long j = jj;

                    for (; j + 4 <= jend; j += 4)
                        micro_2x4(kn, nj, a0, a1, brow + j,
                                  c0 + j, c1 + j, alpha);

                    if (j < jend)
                        micro_tail(2, jend - j, kn, nj,
                                   a0, nk, brow + j, c0 + j, nj, alpha);
                }

                /* possible leftover row */
                if (i < iend) {
                    const double *a0 = A + i * nk + kk;
                    double       *c0 = C + i * nj;

                    long j = jj;

                    for (; j + 4 <= jend; j += 4)
                        micro_1x4(kn, nj, a0, brow + j, c0 + j, alpha);

                    if (j < jend)
                        micro_tail(1, jend - j, kn, nj,
                                   a0, nk, brow + j, c0 + j, nj, alpha);
                }
            }
        }
    }
}
