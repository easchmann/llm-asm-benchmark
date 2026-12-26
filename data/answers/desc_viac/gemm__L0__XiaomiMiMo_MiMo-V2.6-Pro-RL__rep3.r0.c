/*
 * gemm:   C = beta * C + alpha * A * B        (all row-major)
 *
 * Layouts (row-major):
 *   A : ni x nk   element (i,k) at A[i*nk + k]
 *   B : nk x nj   element (k,j) at B[k*nj + j]
 *   C : ni x nj   element (i,j) at C[i*nj + j]
 *
 * Algorithm
 *   1. Multiply the whole of C by beta, exactly as the reference does.
 *   2. Add  alpha * A * B  using a cache blocked and packed algorithm:
 *        * the A and B blocks are copied ("packed") into compact buffers so
 *          that every inner-loop access is contiguous,
 *        * an MR x NR tile of C is accumulated in registers over the packed
 *          k-panel and is written back to memory only once per tile.
 *      The inner loop is a plain, dependency-free strided-free axpy of the
 *      packed B row, so gcc auto-vectorizes it with no intrinsics.
 */

/* micro-tile dimensions, chosen according to the ISA that gcc targets */
#if defined(__AVX512F__)
#  define MR 8
#  define NR 8
#elif defined(__AVX2__)
#  define MR 4
#  define NR 8
#else
#  define MR 4
#  define NR 4
#endif

/* cache blocks */
#define MC 128          /* rows of a C block          */
#define KC 128          /* length of a k-panel        */
#define NC 128          /* columns of a C block       */

/*
 * pack_A: copy the mc x kc panel of A (row stride lda) into
 *         [ (k, i) -> ib*kc*MR + k*MR + i ] (ib = i/MR), zero-padding the
 *         last (possibly partial) MR group of rows.
 */
static void pack_A(long mc, long kc,
                   const double *restrict A, long lda,
                   double *restrict dst)
{
    long ib = 0;

    for (long i0 = 0; i0 < mc; i0 += MR, ib++) {
        double *restrict d       = dst + ib * kc * MR;
        const double *restrict s = A + i0 * lda;
        long rows = mc - i0;

        if (rows > MR) rows = MR;

        for (long k = 0; k < kc; k++) {
            double *restrict dr       = d + k * MR;
            const double *restrict sr = s + k;
            long i = 0;

            for (; i < rows; i++) dr[i] = sr[i * lda];
            for (; i < MR;    i++) dr[i] = 0.0;
        }
    }
}

/*
 * pack_B: copy the kc x nc panel of B (row stride ldb) into
 *         [ (k, j) -> jb*kc*NR + k*NR + j ] (jb = j/NR), zero-padding the
 *         last (possibly partial) NR group of columns.
 */
static void pack_B(long kc, long nc,
                   const double *restrict B, long ldb,
                   double *restrict dst)
{
    long jb = 0;

    for (long j0 = 0; j0 < nc; j0 += NR, jb++) {
        double *restrict d       = dst + jb * kc * NR;
        const double *restrict s = B + j0;
        long cols = nc - j0;

        if (cols > NR) cols = NR;

        for (long k = 0; k < kc; k++) {
            double *restrict dr       = d + k * NR;
            const double *restrict sr = s + k * ldb;
            long j = 0;

            for (; j < cols; j++) dr[j] = sr[j];
            for (; j < NR;   j++) dr[j] = 0.0;
        }
    }
}

/*
 * micro: M x N accumulation  C += alpha * A * B  for one tile of C.
 *        ap : kc x MR packed panel of A
 *        bp : kc x NR packed panel of B
 *        C  : pointer to the (0,0) element of the tile, row stride ldc
 *        mr : valid rows of the tile (1..MR)
 *        nr : valid columns of the tile (1..NR)
 */
static inline void micro(long kc,
                         const double *restrict ap,
                         const double *restrict bp,
                         double *restrict C, long ldc,
                         long mr, long nr, double alpha)
{
    double acc[MR][NR];

    for (int i = 0; i < MR; i++)
        for (int j = 0; j < NR; j++)
            acc[i][j] = 0.0;

    for (long k = 0; k < kc; k++) {
        const double *restrict bk = bp + k * NR;

        for (int i = 0; i < MR; i++) {
            double a = alpha * ap[k * MR + i];

            for (int j = 0; j < NR; j++)
                acc[i][j] += a * bk[j];
        }
    }

    for (long i = 0; i < mr; i++) {
        double *restrict cr = C + i * ldc;

        for (long j = 0; j < nr; j++)
            cr[j] += acc[i][j];
    }
}

void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* ---------------------------------------------------------------- */
    /* C = beta * C                                                      */
    /* ---------------------------------------------------------------- */
    if (beta != 1.0) {
        const long n = ni * nj;

        for (long t = 0; t < n; t++) C[t] *= beta;
    }

    /* ---------------------------------------------------------------- */
    /* very small problems: the packing would cost more than it saves    */
    /* ---------------------------------------------------------------- */
    if (ni <= 32 && nj <= 32 && nk <= 32) {
        for (long i = 0; i < ni; i++) {
            double *restrict cr = C + i * nj;

            for (long k = 0; k < nk; k++) {
                const double a = alpha * A[i * nk + k];
                const double *restrict br = B + k * nj;

                for (long j = 0; j < nj; j++)
                    cr[j] += a * br[j];
            }
        }
        return;
    }

    {
        /* pack buffers (fixed sized, never fully touched for small inputs) */
        double apack[MC * KC];
        double bpack[KC * NC];

        for (long jc = 0; jc < nj; jc += NC) {
            const long nc = (nj - jc < NC) ? (nj - jc) : NC;

            for (long pc = 0; pc < nk; pc += KC) {
                const long kc = (nk - pc < KC) ? (nk - pc) : KC;

                /* B panel: kc x nc */
                pack_B(kc, nc, B + pc * nj + jc, nj, bpack);

                for (long ic = 0; ic < ni; ic += MC) {
                    const long mc = (ni - ic < MC) ? (ni - ic) : MC;

                    /* A panel: mc x kc */
                    pack_A(mc, kc, A + ic * nk + pc, nk, apack);

                    for (long jr = 0, jb = 0; jr < nc; jr += NR, jb++) {
                        const long nr = (nc - jr < NR) ? (nc - jr) : NR;
                        const double *restrict bp = bpack + jb * kc * NR;

                        for (long ir = 0, ib = 0; ir < mc; ir += MR, ib++) {
                            const long mr = (mc - ir < MR) ? (mc - ir) : MR;

                            micro(kc, apack + ib * kc * MR, bp,
                                  C + (ic + ir) * nj + (jc + jr), nj,
                                  mr, nr, alpha);
                        }
                    }
                }
            }
        }
    }
}
