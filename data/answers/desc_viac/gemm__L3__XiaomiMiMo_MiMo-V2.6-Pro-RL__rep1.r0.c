/*
 * gemm :  C := alpha * A * B + beta * C
 *
 * Row-major storage:
 *      A : ni x nk   (element (i,k) at A[i*nk + k])
 *      B : nk x nj   (element (k,j) at B[k*nj + j])
 *      C : ni x nj   (element (i,j) at C[i*nj + j])
 *
 * A, B and C do not overlap.
 *
 * The computation is cache blocked (MC x NC tiles of C with a KC-wide
 * inner panel) and register blocked (MR x NR).  The products for a given
 * output element are accumulated, in increasing order of k, in one and the
 * same double variable; the tile buffer simply carries that running sum
 * across cache blocks, so the summation order -- and hence the rounding --
 * is the same as in a plain i-j-k triple loop.  On exit the tile is scaled
 * by alpha, added to C scaled by beta, and written back.
 *
 * No allocation is used; only a small stack tile is required.
 */

#define GEMM_MC 64   /* rows of C processed per cache block   */
#define GEMM_NC 64   /* cols of C processed per cache block   */
#define GEMM_KC 128  /* inner (k) panel length                */
#define GEMM_MR 4    /* register blocking in the row direction */
#define GEMM_NR 4    /* register blocking in the col direction */

/*
 * Accumulate an MR x NR block:
 *      cm(mc x nc, ld = ldc) += ap(mc x kc, ld = lda) * bp(kc x nc, ld = ldb)
 * The block is read at entry (it holds the running sum of the
 * already processed k panels) and written back at exit.  Specialized
 * fully unrolled version for the common 4 x 4 case;  16 accumulators
 * are kept in registers together with the four A values and the four
 * B values of the current k.
 */
static void gemm_acc_4x4(double *restrict cm, long ldc,
                         const double *restrict ap, long lda,
                         const double *restrict bp, long ldb,
                         int kc)
{
    const double *restrict a0 = ap;
    const double *restrict a1 = ap + lda;
    const double *restrict a2 = ap + 2 * lda;
    const double *restrict a3 = ap + 3 * lda;
    double *restrict c0 = cm;
    double *restrict c1 = cm + ldc;
    double *restrict c2 = cm + 2 * ldc;
    double *restrict c3 = cm + 3 * ldc;

    double r00 = c0[0], r01 = c0[1], r02 = c0[2], r03 = c0[3];
    double r10 = c1[0], r11 = c1[1], r12 = c1[2], r13 = c1[3];
    double r20 = c2[0], r21 = c2[1], r22 = c2[2], r23 = c2[3];
    double r30 = c3[0], r31 = c3[1], r32 = c3[2], r33 = c3[3];

    int k;
    for (k = 0; k < kc; ++k) {
        const double *restrict br = bp + (long)k * ldb;
        const double b0 = br[0], b1 = br[1], b2 = br[2], b3 = br[3];
        const double v0 = a0[k], v1 = a1[k], v2 = a2[k], v3 = a3[k];

        r00 += v0 * b0;
        r01 += v0 * b1;
        r02 += v0 * b2;
        r03 += v0 * b3;
        r10 += v1 * b0;
        r11 += v1 * b1;
        r12 += v1 * b2;
        r13 += v1 * b3;
        r20 += v2 * b0;
        r21 += v2 * b1;
        r22 += v2 * b2;
        r23 += v2 * b3;
        r30 += v3 * b0;
        r31 += v3 * b1;
        r32 += v3 * b2;
        r33 += v3 * b3;
    }

    c0[0] = r00; c0[1] = r01; c0[2] = r02; c0[3] = r03;
    c1[0] = r10; c1[1] = r11; c1[2] = r12; c1[3] = r13;
    c2[0] = r20; c2[1] = r21; c2[2] = r22; c2[3] = r23;
    c3[0] = r30; c3[1] = r31; c3[2] = r32; c3[3] = r33;
}

/*
 * Same as gemm_acc_4x4 but for a partial block on the boundaries of the
 * tile:  1 <= mc <= 4 and 1 <= nc <= 4.
 */
static void gemm_acc_general(double *restrict cm, long ldc,
                             const double *restrict ap, long lda,
                             const double *restrict bp, long ldb,
                             int mc, int nc, int kc)
{
    double reg[GEMM_MR][GEMM_NR];
    int i, j, k;

    for (i = 0; i < mc; ++i)
        for (j = 0; j < nc; ++j)
            reg[i][j] = cm[(long)i * ldc + j];

    for (k = 0; k < kc; ++k) {
        const double *restrict br = bp + (long)k * ldb;
        for (i = 0; i < mc; ++i) {
            const double av = ap[(long)i * lda + k];
            for (j = 0; j < nc; ++j)
                reg[i][j] += av * br[j];
        }
    }

    for (i = 0; i < mc; ++i)
        for (j = 0; j < nc; ++j)
            cm[(long)i * ldc + j] = reg[i][j];
}

/*
 *  C := alpha * A * B + beta * C
 */
void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double tile[GEMM_MC * GEMM_NC];
    long ib, jb, kb;

    if (ni <= 0 || nj <= 0 || nk <= 0)
        return;

    for (jb = 0; jb < nj; jb += GEMM_NC) {
        const long jmax = (jb + GEMM_NC < nj) ? jb + GEMM_NC : nj;

        for (ib = 0; ib < ni; ib += GEMM_MC) {
            const long imax = (ib + GEMM_MC < ni) ? ib + GEMM_MC : ni;

            /* zero the live part of the accumulator tile */
            {
                long r, c;
                for (r = 0; r < imax - ib; ++r) {
                    double *restrict tp = tile + r * GEMM_NC;
                    for (c = 0; c < jmax - jb; ++c)
                        tp[c] = 0.0;
                }
            }

            for (kb = 0; kb < nk; kb += GEMM_KC) {
                const long kmax = (kb + GEMM_KC < nk) ? kb + GEMM_KC : nk;
                const int kc = (int)(kmax - kb);
                long i, j;

                for (j = jb; j < jmax; j += GEMM_NR) {
                    const long nt = jmax - j;
                    const int nc = (int)(nt < GEMM_NR ? nt : GEMM_NR);

                    for (i = ib; i < imax; i += GEMM_MR) {
                        const long mt = imax - i;
                        const int mc = (int)(mt < GEMM_MR ? mt : GEMM_MR);

                        double *restrict cm =
                            tile + (i - ib) * GEMM_NC + (j - jb);
                        const double *restrict ap = A + i * nk + kb;
                        const double *restrict bp = B + kb * nj + j;

                        if (mc == GEMM_MR && nc == GEMM_NR)
                            gemm_acc_4x4(cm, GEMM_NC, ap, nk, bp, nj, kc);
                        else
                            gemm_acc_general(cm, GEMM_NC, ap, nk, bp, nj,
                                             mc, nc, kc);
                    }
                }
            }

            /* write back:  C = alpha * tile + beta * C */
            {
                long r, c;
                for (r = 0; r < imax - ib; ++r) {
                    double *restrict cr = C + (ib + r) * nj + jb;
                    const double *restrict tp = tile + r * GEMM_NC;
                    for (c = 0; c < jmax - jb; ++c)
                        cr[c] = alpha * tp[c] + beta * cr[c];
                }
            }
        }
    }
}
