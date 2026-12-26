/*
 * mm2 :  D <- beta * D + (alpha * A * B) * C
 *
 *   A   : ni x nk          B  : nk x nj
 *   C   : nj x nl          D  : ni x nl   (D is both input and output)
 *   tmp : ni x nj          (scratch; holds alpha * A * B on exit)
 *
 * All matrices are row-major: element (i, j) of a matrix with c columns is at
 * index i*c + j.  No two arrays overlap.  All sizes are at least 1.
 *
 * Both GEMMs are carried out by a cache-blocked, register-tiled kernel
 * ("micro kernel"):
 *   - one MR x NR tile of the result is accumulated in registers while k is
 *     streamed, so the inner loop has no traffic on the result array;
 *   - alpha is applied once per row entry of A (i.e. the products are formed
 *     exactly as (alpha*A)*B, as in the reference code);
 *   - the alpha == 1 and beta == 0 cases are selected outside of the inner
 *     loop, which is both cheap and exact;
 *   - tiles that are not a full MR x NR block (borders) are processed by a
 *     small generic kernel that is used only for the edges.
 */

/* ---------------------------------------------------------- register tile */
#define MR 4        /* rows of the result tile               */
#define NR 8        /* columns of the result tile            */

/* --------------------------------------------------------------- blocking */
#define MC 48       /* m - direction (rows of A / C)         */
#define NC 128      /* n - direction (columns of B / C)      */
#define KC 128      /* k - direction (inner length)          */

/*
 * Helpers to generate an explicitly unrolled accumulation over the NR columns.
 * Distinct scalar accumulator names make it easy for the compiler to keep the
 * tile in registers and to SLP-vectorize the columns.
 */
#define DECL_R(r)                                              \
    double acc##r##0 = 0.0, acc##r##1 = 0.0, acc##r##2 = 0.0,  \
           acc##r##3 = 0.0, acc##r##4 = 0.0, acc##r##5 = 0.0,  \
           acc##r##6 = 0.0, acc##r##7 = 0.0

#define STEP_R(r)                                               \
    do {                                                        \
        acc##r##0 += a##r * b0;                                 \
        acc##r##1 += a##r * b1;                                 \
        acc##r##2 += a##r * b2;                                 \
        acc##r##3 += a##r * b3;                                 \
        acc##r##4 += a##r * b4;                                 \
        acc##r##5 += a##r * b5;                                 \
        acc##r##6 += a##r * b6;                                 \
        acc##r##7 += a##r * b7;                                 \
    } while (0)

#define SAVE_R(r)                                               \
    do {                                                        \
        double *o_ = res + (r) * NR;                            \
        o_[0] = acc##r##0; o_[1] = acc##r##1;                   \
        o_[2] = acc##r##2; o_[3] = acc##r##3;                   \
        o_[4] = acc##r##4; o_[5] = acc##r##5;                   \
        o_[6] = acc##r##6; o_[7] = acc##r##7;                   \
    } while (0)


/*
 * Combine an MR x NR result tile (stored in res, row major) with the
 * destination tile Cp:
 *   init != 0 :  Cp = beta * Cp + res   (or Cp = res when beta == 0)
 *   init == 0 :  Cp += res
 */
static void store_tile(long mr, long nr,
                       double * restrict Cp, long ldc,
                       const double * restrict res,
                       double beta, int init)
{
    if (init) {
        if (beta == 0.0) {
            for (long i = 0; i < mr; ++i)
                for (long j = 0; j < nr; ++j)
                    Cp[i * ldc + j] = res[i * NR + j];
        } else {
            for (long i = 0; i < mr; ++i)
                for (long j = 0; j < nr; ++j)
                    Cp[i * ldc + j] = beta * Cp[i * ldc + j] + res[i * NR + j];
        }
    } else {
        for (long i = 0; i < mr; ++i)
            for (long j = 0; j < nr; ++j)
                Cp[i * ldc + j] += res[i * NR + j];
    }
}


/*
 * Full MR x NR micro kernel:
 *   Cp (4 x 8) <- Cp (+ beta scaling) + scale * Ap (4 x k) * Bp (k x 8)
 *   Ap -> row i starts at Ap[i*lda], Bp -> column j is Bp[j] with Bp advancing
 *   by ldb per k, Cp -> row i starts at Cp[i*ldc].
 */
static void micro_full(long k, double scale,
                       const double * restrict Ap, long lda,
                       const double * restrict Bp, long ldb,
                       double * restrict Cp, long ldc,
                       double beta, int init)
{
    double res[MR * NR];

    DECL_R(0);
    DECL_R(1);
    DECL_R(2);
    DECL_R(3);

    if (scale == 1.0) {
        for (long kk = 0; kk < k; ++kk) {
            const double * restrict bk = Bp + kk * ldb;

            double a0 = Ap[kk],
                   a1 = Ap[lda + kk],
                   a2 = Ap[2 * lda + kk],
                   a3 = Ap[3 * lda + kk];

            double b0 = bk[0], b1 = bk[1], b2 = bk[2], b3 = bk[3],
                   b4 = bk[4], b5 = bk[5], b6 = bk[6], b7 = bk[7];

            STEP_R(0);
            STEP_R(1);
            STEP_R(2);
            STEP_R(3);
        }
    } else {
        for (long kk = 0; kk < k; ++kk) {
            const double * restrict bk = Bp + kk * ldb;

            double a0 = scale * Ap[kk],
                   a1 = scale * Ap[lda + kk],
                   a2 = scale * Ap[2 * lda + kk],
                   a3 = scale * Ap[3 * lda + kk];

            double b0 = bk[0], b1 = bk[1], b2 = bk[2], b3 = bk[3],
                   b4 = bk[4], b5 = bk[5], b6 = bk[6], b7 = bk[7];

            STEP_R(0);
            STEP_R(1);
            STEP_R(2);
            STEP_R(3);
        }
    }

    SAVE_R(0);
    SAVE_R(1);
    SAVE_R(2);
    SAVE_R(3);

    store_tile(MR, NR, Cp, ldc, res, beta, init);
}


/*
 * Fallback micro kernel for the border tiles: 1 <= mr <= MR, 1 <= nr <= NR.
 * Only the needed elements are read and written.
 */
static void micro_tail(long mr, long nr, long k, double scale,
                       const double * restrict Ap, long lda,
                       const double * restrict Bp, long ldb,
                       double * restrict Cp, long ldc,
                       double beta, int init)
{
    double acc[MR][NR];
    double res[MR * NR];

    for (long i = 0; i < MR; ++i)
        for (long j = 0; j < NR; ++j)
            acc[i][j] = 0.0;

    for (long kk = 0; kk < k; ++kk) {
        const double * restrict bk = Bp + kk * ldb;
        for (long i = 0; i < mr; ++i) {
            double a = scale * Ap[i * lda + kk];
            for (long j = 0; j < nr; ++j)
                acc[i][j] += a * bk[j];
        }
    }

    for (long i = 0; i < MR; ++i)
        for (long j = 0; j < NR; ++j)
            res[i * NR + j] = acc[i][j];

    store_tile(mr, nr, Cp, ldc, res, beta, init);
}


/*
 * Blocked GEMM:  C (m x n) <- beta * C + scale * A (m x k) * B (k x n)
 * row major: lda = k, ldb = n, ldc = n (typical use).
 *
 * Loop order (j, k, i) keeps a panel of B in cache while sweeping over rows of
 * A, and keeps a panel of A in cache while sweeping over columns of B.  Each
 * block of k contributes to the destination exactly once; the beta-scaling is
 * applied only for the very first block of k, afterwards the result tile is
 * simply accumulated.
 */
static void gemm_ab(long m, long k, long n,
                    double scale, double beta,
                    const double * restrict A, long lda,
                    const double * restrict B, long ldb,
                    double * restrict C, long ldc)
{
    if (k == 0) {
        /* No products accumulate: the result is just beta * C. */
        for (long i = 0; i < m; ++i)
            for (long j = 0; j < n; ++j)
                C[i * ldc + j] *= beta;
        return;
    }

    for (long j0 = 0; j0 < n; j0 += NC) {
        long j1 = j0 + NC;
        if (j1 > n) j1 = n;

        for (long k0 = 0; k0 < k; k0 += KC) {
            long k1 = k0 + KC;
            if (k1 > k) k1 = k;
            long kb = k1 - k0;
            int init = (k0 == 0);

            for (long i0 = 0; i0 < m; i0 += MC) {
                long i1 = i0 + MC;
                if (i1 > m) i1 = m;

                for (long ii = i0; ii < i1; ii += MR) {
                    long i2 = ii + MR;
                    if (i2 > i1) i2 = i1;
                    long mr = i2 - ii;

                    for (long jj = j0; jj < j1; jj += NR) {
                        long j2 = jj + NR;
                        if (j2 > j1) j2 = j1;
                        long nr = j2 - jj;

                        const double * restrict Ap = A + ii * lda + k0;
                        const double * restrict Bp = B + k0 * ldb + jj;
                        double * restrict Cp = C + ii * ldc + jj;

                        if (mr == MR && nr == NR)
                            micro_full(kb, scale, Ap, lda, Bp, ldb,
                                       Cp, ldc, beta, init);
                        else
                            micro_tail(mr, nr, kb, scale, Ap, lda, Bp, ldb,
                                       Cp, ldc, beta, init);
                    }
                }
            }
        }
    }
}


void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A,
         const double *B,
         const double *C,
         double *D)
{
    /* tmp (ni x nj) = alpha * A (ni x nk) * B (nk x nj) */
    gemm_ab(ni, nk, nj, alpha, 0.0, A, nk, B, nj, tmp, nj);

    /* D (ni x nl) = beta * D + tmp (ni x nj) * C (nj x nl) */
    gemm_ab(ni, nj, nl, 1.0, beta, tmp, nj, C, nl, D, nl);
}
