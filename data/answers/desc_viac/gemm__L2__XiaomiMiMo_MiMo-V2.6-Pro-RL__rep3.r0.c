/* =====================================================================
 * gemm:  C = alpha * A * B + beta * C
 *
 * A : ni x nk   row-major   (A(i,k) = A[i*nk + k])
 * B : nk x nj   row-major   (B(k,j) = B[k*nj + j])
 * C : ni x nj   row-major   (C(i,j) = C[i*nj + j])
 *
 * Strategy
 * --------
 * 1) C is scaled by beta with one linear pass over C (beta == 0 writes
 *    zeros, so stray garbage in C cannot leak into the result).
 * 2) alpha*A*B is added by a blocked GEMM:  the (i, j, k) index space is
 *    cut into tiles whose working panels stay in the caches, and inside a
 *    tile only outer products
 *
 *           C(:,j) += alpha * A(i,:) * B(:,j)
 *
 *    are formed.  A micro kernel keeps TNR = 8 consecutive columns of one
 *    row of C in registers while streaming a whole k-tile, so a block of C
 *    is loaded and stored only once per k-tile and the inner loop is a
 *    plain 8-wide update that the compiler can auto-vectorise.  k is
 *    always traversed in increasing order, so each inner product is summed
 *    in the same order as in a naive triple loop.
 * ================================================================== */

/* ---- tile sizes --------------------------------------------------- */
#define TMC 32     /* rows of C per i-tile                            */
#define TNC 128    /* columns of C per j-tile                         */
#define TKC 128    /* length of a k-tile                              */
#define TNR 8      /* columns kept in registers by the micro kernel   */

/* ---- one accumulate step on the eight register accumulators ------- */
#define ACC8(AV, BP)                     \
    do {                                 \
        ac0 += (AV) * (BP)[0];            \
        ac1 += (AV) * (BP)[1];            \
        ac2 += (AV) * (BP)[2];            \
        ac3 += (AV) * (BP)[3];            \
        ac4 += (AV) * (BP)[4];            \
        ac5 += (AV) * (BP)[5];            \
        ac6 += (AV) * (BP)[6];            \
        ac7 += (AV) * (BP)[7];            \
    } while (0)

/*
 * c[1 x 8] += alpha * a[1 x kc] * b[kc x 8]
 * a is contiguous, b is stored with row stride ldb.
 */
static void kernel8(double * restrict c, const double * restrict a,
                    const double * restrict b, long ldb, long kc,
                    double alpha)
{
    double ac0 = c[0], ac1 = c[1], ac2 = c[2], ac3 = c[3];
    double ac4 = c[4], ac5 = c[5], ac6 = c[6], ac7 = c[7];
    const double *bp = b;

    /* two k steps per iteration: 16 independent accumulation chains */
    while (kc >= 2) {
        const double av0 = alpha * a[0];
        const double av1 = alpha * a[1];

        ACC8(av0, bp);
        ACC8(av1, (bp + ldb));

        a += 2;
        bp += 2 * ldb;
        kc -= 2;
    }
    if (kc != 0) {
        const double av0 = alpha * a[0];
        ACC8(av0, bp);
    }

    c[0] = ac0; c[1] = ac1; c[2] = ac2; c[3] = ac3;
    c[4] = ac4; c[5] = ac5; c[6] = ac6; c[7] = ac7;
}

/*
 * c[1 x nr] += alpha * a[1 x kc] * b[kc x nr],   1 <= nr <= TNR.
 * Used for the ragged right-hand side of a column tile.
 */
static void kernel_tail(double * restrict c, const double * restrict a,
                        const double * restrict b, long ldb, long kc,
                        double alpha, long nr)
{
    double s[TNR];
    const double *bp = b;
    long j, k;

    for (j = 0; j < nr; ++j) s[j] = c[j];

    for (k = 0; k < kc; ++k) {
        const double av = alpha * a[k];
        for (j = 0; j < nr; ++j) s[j] += av * bp[j];
        bp += ldb;
    }

    for (j = 0; j < nr; ++j) c[j] = s[j];
}

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* the three arrays are guaranteed not to overlap */
    double * restrict Cp = C;
    const double * restrict Ap = A;
    const double * restrict Bp = B;
    long i, i0, j0, k0, ii;

    /* -------- C = beta * C ----------------------------------------- */
    if (beta != 1.0) {
        const long n = ni * nj;
        if (beta == 0.0) {
            for (i = 0; i < n; ++i) Cp[i] = 0.0;
        } else {
            for (i = 0; i < n; ++i) Cp[i] *= beta;
        }
    }

    if (alpha == 0.0) return;

    /* -------- C = C + alpha * A * B -------------------------------- */
    for (i0 = 0; i0 < ni; i0 += TMC) {
        long ib = ni - i0;
        if (ib > TMC) ib = TMC;

        for (j0 = 0; j0 < nj; j0 += TNC) {
            long jb = nj - j0;
            if (jb > TNC) jb = TNC;

            for (k0 = 0; k0 < nk; k0 += TKC) {
                long kb = nk - k0;
                if (kb > TKC) kb = TKC;

                for (ii = 0; ii < ib; ++ii) {
                    const long row = i0 + ii;
                    double * restrict cr = Cp + row * nj + j0;
                    const double * restrict ar = Ap + row * nk + k0;
                    const double * restrict br = Bp + k0 * nj + j0;
                    long jc;

                    for (jc = 0; jc + TNR <= jb; jc += TNR)
                        kernel8(cr + jc, ar, br + jc, nj, kb, alpha);

                    if (jc < jb)
                        kernel_tail(cr + jc, ar, br + jc, nj, kb,
                                    alpha, jb - jc);
                }
            }
        }
    }
}
