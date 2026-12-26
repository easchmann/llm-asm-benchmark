/*
 *  gemm.c  --  C := alpha * A * B + beta * C
 *
 *    A : ni x nk, row major (element (i,k) at A[i*nk + k])
 *    B : nk x nj, row major (element (k,j) at B[k*nj + j])
 *    C : ni x nj, row major (element (i,j) at C[i*nj + j]), read and written
 *    A, B and C are disjoint; ni, nj, nk >= 1.
 *
 *  Cache blocked ("Goto"-style) GEMM with an MR x NR register tile.
 *  Plain C11, no intrinsics and no inline assembly: the small fixed size
 *  loops of the micro kernels are meant to be turned into packed SIMD code
 *  by the compiler.
 */

#define MR 4        /* rows    of a micro tile                 */
#define NR 4        /* columns of a micro tile                 */
#define MC 64       /* rows    of a cache panel of A and C     */
#define KC 256      /* length  of a cache panel along k        */
#define NC 256      /* columns of a cache panel of B and C     */

static long gmin(long a, long b)
{
    return a < b ? a : b;
}

/*
 *  Micro kernel for a complete MR x NR tile:
 *      C[MR x NR] += alpha * A[MR x kk] * B[kk x NR]
 *  All bounds are compile time constants, so this is fully unrollable and
 *  vectorisable.
 */
static void micro_kernel_full(long kk, double alpha,
                              const double *A, long lda,
                              const double *B, long ldb,
                              double *C, long ldc)
{
    double acc[MR][NR];
    long k;
    int m, n;

    for (m = 0; m < MR; ++m)
        for (n = 0; n < NR; ++n)
            acc[m][n] = 0.0;

    for (k = 0; k < kk; ++k) {
        const double *bp = B + k * ldb;

        for (m = 0; m < MR; ++m) {
            double a = alpha * A[m * lda + k];

            for (n = 0; n < NR; ++n)
                acc[m][n] += a * bp[n];
        }
    }

    for (m = 0; m < MR; ++m)
        for (n = 0; n < NR; ++n)
            C[m * ldc + n] += acc[m][n];
}

/*
 *  Same for a ragged edge tile: 1 <= mr <= MR, 1 <= nr <= NR.
 */
static void micro_kernel_tail(long kk, double alpha,
                              const double *A, long lda,
                              const double *B, long ldb,
                              double *C, long ldc,
                              int mr, int nr)
{
    double acc[MR][NR];
    long k;
    int m, n;

    for (m = 0; m < MR; ++m)
        for (n = 0; n < NR; ++n)
            acc[m][n] = 0.0;

    for (k = 0; k < kk; ++k) {
        const double *bp = B + k * ldb;

        for (m = 0; m < mr; ++m) {
            double a = alpha * A[m * lda + k];

            for (n = 0; n < nr; ++n)
                acc[m][n] += a * bp[n];
        }
    }

    for (m = 0; m < mr; ++m)
        for (n = 0; n < nr; ++n)
            C[m * ldc + n] += acc[m][n];
}

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    long i, j;
    long i0, j0, k0, i1, j1, k1;

    /* ---- C := beta * C -------------------------------------------------
       beta == 0 is handled as "overwrite C": the old content of C is not
       read, so NaNs/Infs already stored in C cannot contaminate the result
       (standard BLAS convention).                                     */
    if (beta == 0.0) {
        for (i = 0; i < ni; ++i) {
            double *Ci = C + i * nj;

            for (j = 0; j < nj; ++j)
                Ci[j] = 0.0;
        }
    } else if (beta != 1.0) {
        for (i = 0; i < ni; ++i) {
            double *Ci = C + i * nj;

            for (j = 0; j < nj; ++j)
                Ci[j] *= beta;
        }
    }

    /* alpha == 0: nothing left to add (A and B are not referenced). */
    if (alpha == 0.0)
        return;

    /* ---- C += alpha * A * B -------------------------------------------
       Loop order: panels of C (i0 x j0), blocked along k, then the
       MR x NR register tiles of the current panel.                      */
    for (i0 = 0; i0 < ni; i0 += MC) {
        i1 = gmin(i0 + MC, ni);

        for (j0 = 0; j0 < nj; j0 += NC) {
            j1 = gmin(j0 + NC, nj);

            for (k0 = 0; k0 < nk; k0 += KC) {
                k1 = gmin(k0 + KC, nk);

                for (i = i0; i < i1; i += MR) {
                    int mr = (int)gmin(MR, i1 - i);

                    for (j = j0; j < j1; j += NR) {
                        int nr = (int)gmin(NR, j1 - j);
                        const double *Ap = A + i * nk + k0;
                        const double *Bp = B + k0 * nj + j;
                        double *Cp = C + i * nj + j;

                        if (mr == MR && nr == NR)
                            micro_kernel_full(k1 - k0, alpha,
                                              Ap, nk, Bp, nj, Cp, nj);
                        else
                            micro_kernel_tail(k1 - k0, alpha,
                                              Ap, nk, Bp, nj, Cp, nj, mr, nr);
                    }
                }
            }
        }
    }
}
