/*
 *  G = (A*B) * (C*D)
 *
 *      A : ni x nk     B : nk x nj     E : ni x nj  (= A*B)
 *      C : nj x nm     D : nm x nl     F : nj x nl  (= C*D)
 *      G : ni x nl                    (= E*F)
 *
 *  All matrices are row-major:  M(i,j) = M[i*ncols + j].
 *
 *  The three products are evaluated with a cache-blocked GEMM whose inner
 *  kernel is a small register-blocked 2x8 tile.  For every output element the
 *  summands are accumulated strictly in increasing order of the inner index k
 *  (the k block loop only splits the chain into contiguous, left-associated
 *  chunks, which is numerically identical to a single left-to-right chain), so
 *  the results are the same as the reference loop nest (up to the usual
 *  compiler FP contraction of multiply/add into FMA).
 */

#define GEMM_MR 2      /* rows of the register tile    */
#define GEMM_NR 8      /* columns of the register tile */
#define GEMM_MC 128    /* rows of the cache tile       */
#define GEMM_KC 128    /* depth of the k block         */
#define GEMM_NC 128    /* columns of the cache tile    */

/*
 *  Inner kernel:  C[2x8] += A[2 x kc] * B[kc x 8]
 *  ldc/lda/ldb are the leading dimensions of the (sub)matrices.
 */
static void gemm_kernel(long kc,
                        double * restrict C, long ldc,
                        const double * restrict A, long lda,
                        const double * restrict B, long ldb)
{
    double c00 = C[0 * ldc + 0], c01 = C[0 * ldc + 1];
    double c02 = C[0 * ldc + 2], c03 = C[0 * ldc + 3];
    double c04 = C[0 * ldc + 4], c05 = C[0 * ldc + 5];
    double c06 = C[0 * ldc + 6], c07 = C[0 * ldc + 7];

    double c10 = C[1 * ldc + 0], c11 = C[1 * ldc + 1];
    double c12 = C[1 * ldc + 2], c13 = C[1 * ldc + 3];
    double c14 = C[1 * ldc + 4], c15 = C[1 * ldc + 5];
    double c16 = C[1 * ldc + 6], c17 = C[1 * ldc + 7];

    long p;
    for (p = 0; p < kc; ++p) {
        const double a0 = A[p];
        const double a1 = A[lda + p];
        const double *bp = B + p * ldb;

        c00 += a0 * bp[0];  c01 += a0 * bp[1];
        c02 += a0 * bp[2];  c03 += a0 * bp[3];
        c04 += a0 * bp[4];  c05 += a0 * bp[5];
        c06 += a0 * bp[6];  c07 += a0 * bp[7];

        c10 += a1 * bp[0];  c11 += a1 * bp[1];
        c12 += a1 * bp[2];  c13 += a1 * bp[3];
        c14 += a1 * bp[4];  c15 += a1 * bp[5];
        c16 += a1 * bp[6];  c17 += a1 * bp[7];
    }

    C[0 * ldc + 0] = c00;  C[0 * ldc + 1] = c01;
    C[0 * ldc + 2] = c02;  C[0 * ldc + 3] = c03;
    C[0 * ldc + 4] = c04;  C[0 * ldc + 5] = c05;
    C[0 * ldc + 6] = c06;  C[0 * ldc + 7] = c07;

    C[1 * ldc + 0] = c10;  C[1 * ldc + 1] = c11;
    C[1 * ldc + 2] = c12;  C[1 * ldc + 3] = c13;
    C[1 * ldc + 4] = c14;  C[1 * ldc + 5] = c15;
    C[1 * ldc + 6] = c16;  C[1 * ldc + 7] = c17;
}

/*
 *  Tiny blk of remainder rows/columns (used only at the borders):
 *  C[mr x nr] += A[mr x kc] * B[kc x nr], dot products in increasing p order.
 */
static void gemm_kernel_edge(long mr, long nr, long kc,
                             double * restrict C, long ldc,
                             const double * restrict A, long lda,
                             const double * restrict B, long ldb)
{
    long i, j, p;
    for (i = 0; i < mr; ++i) {
        const double *Ai = A + i * lda;
        double *Ci = C + i * ldc;
        for (j = 0; j < nr; ++j) {
            double s = Ci[j];
            for (p = 0; p < kc; ++p)
                s += Ai[p] * B[p * ldb + j];
            Ci[j] = s;
        }
    }
}

/*
 *  C[m x n] += A[m x k] * B[k x n]   (C arrives already zeroed)
 */
static void gemm(long m, long n, long k,
                 double * restrict C,
                 const double * restrict A,
                 const double * restrict B)
{
    long ii, jj, kk, i, j;
    long iE, jE, kE, kc, mr, nr;

    for (ii = 0; ii < m; ii += GEMM_MC) {
        iE = (ii + GEMM_MC < m) ? ii + GEMM_MC : m;

        for (jj = 0; jj < n; jj += GEMM_NC) {
            jE = (jj + GEMM_NC < n) ? jj + GEMM_NC : n;

            for (kk = 0; kk < k; kk += GEMM_KC) {
                kE = (kk + GEMM_KC < k) ? kk + GEMM_KC : k;
                kc = kE - kk;

                for (i = ii; i < iE; i += GEMM_MR) {
                    mr = (i + GEMM_MR <= iE) ? GEMM_MR : (iE - i);

                    for (j = jj; j < jE; j += GEMM_NR) {
                        nr = (j + GEMM_NR <= jE) ? GEMM_NR : (jE - j);

                        double *Ct = C + i * n + j;
                        const double *At = A + i * k + kk;
                        const double *Bt = B + kk * n + j;

                        if (mr == GEMM_MR && nr == GEMM_NR)
                            gemm_kernel(kc, Ct, n, At, k, Bt, n);
                        else
                            gemm_kernel_edge(mr, nr, kc, Ct, n, At, k, Bt, n);
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j;

    /*  E = A * B    (ni x nk) * (nk x nj)  */
    for (i = 0; i < ni; ++i)
        for (j = 0; j < nj; ++j)
            E[i * nj + j] = 0.0;
    gemm(ni, nj, nk, E, A, B);

    /*  F = C * D    (nj x nm) * (nm x nl)  */
    for (i = 0; i < nj; ++i)
        for (j = 0; j < nl; ++j)
            F[i * nl + j] = 0.0;
    gemm(nj, nl, nm, F, C, D);

    /*  G = E * F    (ni x nj) * (nj x nl)  */
    for (i = 0; i < ni; ++i)
        for (j = 0; j < nl; ++j)
            G[i * nl + j] = 0.0;
    gemm(ni, nl, nj, G, E, F);
}
