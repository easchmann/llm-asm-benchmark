/*
 * gemm :  C := alpha * A * B + beta * C
 *
 *   A : ni x nk  (row-major)
 *   B : nk x nj  (row-major)
 *   C : ni x nj  (row-major, input and output)
 *
 * The three arrays do not overlap and ni, nj, nk >= 1.
 *
 * Strategy:
 *   1. C is scaled by beta first (or zeroed when beta == 0), so that all
 *      update loops can simply *add* into C afterwards.
 *   2. The bulk of the work is done with 4x4 register tiles: the sixteen
 *      partial sums stay in registers (typically four vector registers after
 *      SLP auto-vectorisation of the inner loop), C is stored only once per
 *      tile and the k-loop streams A and B with unit stride inside a tile.
 *   3. Rows/columns that are not a multiple of 4 are handled by a simple
 *      rank-1 update loop, which is also auto-vectorised normally.
 *
 * When alpha == 0 (resp. beta == 0) the usual BLAS convention is followed:
 * A and B (resp. the input values of C) are not referenced.
 */

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The interface guarantees that the three arrays are disjoint.  Using
     * local abused "restrict" aliases lets the compiler emit tight,
     * vectorised loops without run-time alias checks.  All accesses to the
     * arrays below go through these aliases only. */
    double * restrict Cm = C;
    const double * restrict Am = A;
    const double * restrict Bm = B;

    const long ni4 = ni & ~3L;     /* rows fully covered by 4x4 tiles */
    const long nj4 = nj & ~3L;     /* cols fully covered by 4x4 tiles */

    long i, j, k;
    long i0, j0;

    /* ------------------------------------------------------------------
     *  C := beta * C
     * ------------------------------------------------------------------ */
    if (beta == 0.0) {
        /* beta == 0 : C is not referenced on input, so do not read it. */
        for (i = 0; i < ni; ++i) {
            double *c = Cm + i * nj;
            for (j = 0; j < nj; ++j) {
                c[j] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (i = 0; i < ni; ++i) {
            double *c = Cm + i * nj;
            for (j = 0; j < nj; ++j) {
                c[j] *= beta;
            }
        }
    }

    /* ------------------------------------------------------------------
     *  C += alpha * A * B
     * ------------------------------------------------------------------ */
    if (alpha == 0.0) {
        /* alpha == 0 : A and B are not referenced. */
        return;
    }

    /* ---- 4x4 register tiles (rows [0,ni4) x columns [0,nj4)) -------- */
    for (i0 = 0; i0 < ni4; i0 += 4) {
        const double *a0 = Am + i0 * nk;
        const double *a1 = a0 + nk;
        const double *a2 = a1 + nk;
        const double *a3 = a2 + nk;

        for (j0 = 0; j0 < nj4; j0 += 4) {
            double c00 = 0.0, c01 = 0.0, c02 = 0.0, c03 = 0.0;
            double c10 = 0.0, c11 = 0.0, c12 = 0.0, c13 = 0.0;
            double c20 = 0.0, c21 = 0.0, c22 = 0.0, c23 = 0.0;
            double c30 = 0.0, c31 = 0.0, c32 = 0.0, c33 = 0.0;

            for (k = 0; k < nk; ++k) {
                const double *b = Bm + k * nj + j0;

                const double b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
                const double a0k = a0[k], a1k = a1[k], a2k = a2[k], a3k = a3[k];

                c00 += a0k * b0;  c01 += a0k * b1;
                c02 += a0k * b2;  c03 += a0k * b3;

                c10 += a1k * b0;  c11 += a1k * b1;
                c12 += a1k * b2;  c13 += a1k * b3;

                c20 += a2k * b0;  c21 += a2k * b1;
                c22 += a2k * b2;  c23 += a2k * b3;

                c30 += a3k * b0;  c31 += a3k * b1;
                c32 += a3k * b2;  c33 += a3k * b3;
            }

            {
                double *c0 = Cm + i0 * nj + j0;
                double *c1 = c0 + nj;
                double *c2 = c1 + nj;
                double *c3 = c2 + nj;

                c0[0] += alpha * c00;  c0[1] += alpha * c01;
                c0[2] += alpha * c02;  c0[3] += alpha * c03;

                c1[0] += alpha * c10;  c1[1] += alpha * c11;
                c1[2] += alpha * c12;  c1[3] += alpha * c13;

                c2[0] += alpha * c20;  c2[1] += alpha * c21;
                c2[2] += alpha * c22;  c2[3] += alpha * c23;

                c3[0] += alpha * c30;  c3[1] += alpha * c31;
                c3[2] += alpha * c32;  c3[3] += alpha * c33;
            }
        }
    }

    /* ---- trailing columns (nj & 3) of the first ni4 rows ---------- */
    if (nj4 < nj) {
        for (i = 0; i < ni4; ++i) {
            double *c = Cm + i * nj;
            const double *arow = Am + i * nk;

            for (k = 0; k < nk; ++k) {
                const double *b = Bm + k * nj;
                const double a = alpha * arow[k];

                for (j = nj4; j < nj; ++j) {
                    c[j] += a * b[j];
                }
            }
        }
    }

    /* ---- trailing rows (ni & 3), all columns --------------------- */
    for (i = ni4; i < ni; ++i) {
        double *c = Cm + i * nj;
        const double *arow = Am + i * nk;

        for (k = 0; k < nk; ++k) {
            const double *b = Bm + k * nj;
            const double a = alpha * arow[k];

            for (j = 0; j < nj; ++j) {
                c[j] += a * b[j];
            }
        }
    }
}
