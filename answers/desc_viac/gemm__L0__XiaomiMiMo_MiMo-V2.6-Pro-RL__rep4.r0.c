/*
 * gemm:  C = beta * C + alpha * A * B     (all matrices row-major)
 *
 *   A : ni x nk,  B : nk x nj,  C : ni x nj.
 *
 * The implementation is a cache-blocked, register-blocked GEMM:
 *   - C is scaled with beta up front (same as in the reference loop),
 *   - the bulk of the work is done with a 4x4 micro-kernel that keeps a
 *     4x4 block of C in registers over the k loop,
 *   - edging (rows/columns that are not multiples of 4 or too small for the
 *     micro-kernel) is handled by a plain, fully vectorizable i-k-j loop.
 */

#define GM_MC 64      /* rows per C block        */
#define GM_NC 64      /* columns per C block     */
#define GM_KC 128     /* k blocking              */

/*
 *  C(0:4,0:4) += alpha * A(0:4,0:k) * B(0:k,0:4)
 *
 *  C is loaded into registers once and stored once, so the inner loop is
 *  strictly loads + multiply-adds; the order of accumulation over k is the
 *  same as in the reference code.
 */
static void gemm_micro4(long k,
                        const double *restrict A, long lda,
                        const double *restrict B, long ldb,
                        double *restrict C, long ldc,
                        double alpha)
{
    double c00 = C[0],        c01 = C[1],          c02 = C[2],          c03 = C[3];
    double c10 = C[ldc],      c11 = C[ldc + 1],    c12 = C[ldc + 2],    c13 = C[ldc + 3];
    double c20 = C[2 * ldc],  c21 = C[2 * ldc + 1],c22 = C[2 * ldc + 2],c23 = C[2 * ldc + 3];
    double c30 = C[3 * ldc],  c31 = C[3 * ldc + 1],c32 = C[3 * ldc + 2],c33 = C[3 * ldc + 3];
    long t;

    for (t = 0; t < k; ++t) {
        const double *br = B + t * ldb;
        double a0 = alpha * A[t];
        double a1 = alpha * A[lda + t];
        double a2 = alpha * A[2 * lda + t];
        double a3 = alpha * A[3 * lda + t];
        double b0 = br[0], b1 = br[1], b2 = br[2], b3 = br[3];

        c00 += a0 * b0;  c01 += a0 * b1;  c02 += a0 * b2;  c03 += a0 * b3;
        c10 += a1 * b0;  c11 += a1 * b1;  c12 += a1 * b2;  c13 += a1 * b3;
        c20 += a2 * b0;  c21 += a2 * b1;  c22 += a2 * b2;  c23 += a2 * b3;
        c30 += a3 * b0;  c31 += a3 * b1;  c32 += a3 * b2;  c33 += a3 * b3;
    }

    C[0] = c00;    C[1] = c01;    C[2] = c02;    C[3] = c03;
    C[ldc] = c10;  C[ldc + 1] = c11;  C[ldc + 2] = c12;  C[ldc + 3] = c13;
    C[2 * ldc] = c20;  C[2 * ldc + 1] = c21;  C[2 * ldc + 2] = c22;  C[2 * ldc + 3] = c23;
    C[3 * ldc] = c30;  C[3 * ldc + 1] = c31;  C[3 * ldc + 2] = c32;  C[3 * ldc + 3] = c33;
}

/*
 *  C(i0:i1, j0:j1) += alpha * A * B       (already scaled C)
 *
 *  Simple, fully vectorized i-k-j loop, used for the incomplete rows/columns.
 */
static void gemm_add(long i0, long i1, long j0, long j1,
                     long nj, long nk,
                     double alpha,
                     const double *restrict A,
                     const double *restrict B,
                     double *restrict C)
{
    long i, j, k;
    long nc = j1 - j0;

    if (nc <= 0)
        return;

    for (i = i0; i < i1; ++i) {
        const double *ar = A + i * nk;
        double *cr = C + i * nj + j0;

        for (k = 0; k < nk; ++k) {
            double a = alpha * ar[k];
            const double *br = B + k * nj + j0;

            for (j = 0; j < nc; ++j)
                cr[j] += a * br[j];
        }
    }
}

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* local restricted copies keep the exact signature of gemm() while
       still telling the compiler that the three buffers never overlap */
    double *restrict Cw = C;
    const double *restrict Aw = A;
    const double *restrict Bw = B;

    long i, j, ib, jb, kb;
    long iend, jend, kend, kk;
    long ihi, jhi;

    /* ---- C := beta * C ------------------------------------------------- */
    for (i = 0; i < ni; ++i) {
        double *crow = Cw + i * nj;
        for (j = 0; j < nj; ++j)
            crow[j] *= beta;
    }

    /* region handled with the 4x4 micro-kernel */
    ihi = (ni >= 4 && nj >= 4 && nk >= 2) ? (ni - ni % 4) : 0;
    jhi = (ihi != 0) ? (nj - nj % 4) : 0;

    /* ---- main blocked computation ------------------------------------- */
    for (ib = 0; ib < ihi; ib += GM_MC) {
        iend = ib + GM_MC;
        if (iend > ihi)
            iend = ihi;

        for (jb = 0; jb < jhi; jb += GM_NC) {
            jend = jb + GM_NC;
            if (jend > jhi)
                jend = jhi;

            for (kb = 0; kb < nk; kb += GM_KC) {
                kend = kb + GM_KC;
                if (kend > nk)
                    kend = nk;
                kk = kend - kb;

                for (i = ib; i < iend; i += 4) {
                    const double *ap = Aw + i * nk + kb;

                    for (j = jb; j < jend; j += 4) {
                        gemm_micro4(kk,
                                    ap, nk,
                                    Bw + kb * nj + j, nj,
                                    Cw + i * nj + j, nj,
                                    alpha);
                    }
                }
            }
        }
    }

    /* ---- remaining columns and rows ------------------------------------ */
    if (jhi < nj)
        gemm_add(0, ihi, jhi, nj, nj, nk, alpha, Aw, Bw, Cw);

    if (ihi < ni)
        gemm_add(ihi, ni, 0, nj, nj, nk, alpha, Aw, Bw, Cw);
}
