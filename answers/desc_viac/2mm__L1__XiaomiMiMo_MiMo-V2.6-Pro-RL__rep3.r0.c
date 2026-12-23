/* Chained matrix products
 *
 *      tmp <- alpha * A * B          (ni x nk) * (nk x nj) -> ni x nj
 *      D   <- beta  * D + tmp * C    (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are laid out row-major: element (i,j) of a matrix with c
 * columns lives at index i*c + j.  tmp only serves as scratch storage.
 */

/* Cache blocking parameters (in elements of the result tile).  The tile
 * of the result that is kept in L1 is TILE_M * TILE_N doubles = 24 KiB.
 */
#define TILE_M 48
#define TILE_N 64

/* C = beta * C + alpha * (A * B)
 *
 *   A : M x K,  row-major,  row stride lda
 *   B : K x N,  row-major,  row stride ldb
 *   C : M x N,  row-major,  row stride ldc
 *
 * The loop order (row block, column block, k, row, column) keeps a tile
 * of the result and one row of B resident in L1 while the inner loop
 * sweeps contiguous columns of both C and B, and is therefore easy for
 * GCC to auto-vectorize.
 */
static void gemm(long M, long N, long K,
                 double alpha,
                 const double *restrict A, long lda,
                 const double *restrict B, long ldb,
                 double *restrict C, long ldc,
                 double beta)
{
    if (M <= 0 || N <= 0 || K <= 0) return;

    for (long i0 = 0; i0 < M; i0 += TILE_M) {
        long i1 = i0 + TILE_M;
        if (i1 > M) i1 = M;

        for (long j0 = 0; j0 < N; j0 += TILE_N) {
            long j1 = j0 + TILE_N;
            if (j1 > N) j1 = N;
            long w = j1 - j0;

            /* k = 0: initialise the tile of the result.        */
            /* (this is where the beta factor is applied)       */
            {
                const double *restrict b0 = B + j0;      /* B row 0   */
                for (long i = i0; i < i1; ++i) {
                    double t = A[i * lda];               /* A[i][0]   */
                    double *restrict cr = C + i * ldc + j0;
                    if (beta == 0.0) {
                        for (long j = 0; j < w; ++j)
                            cr[j] = t * b0[j];
                    } else {
                        for (long j = 0; j < w; ++j)
                            cr[j] = beta * cr[j] + t * b0[j];
                    }
                }
            }

            /* k = 1 .. K-1: accumulate the remaining products. */
            for (long k = 1; k < K; ++k) {
                const double *restrict bk = B + k * ldb + j0;
                for (long i = i0; i < i1; ++i) {
                    double t = A[i * lda + k];
                    double *restrict cr = C + i * ldc + j0;
                    for (long j = 0; j < w; ++j)
                        cr[j] += t * bk[j];
                }
            }

            /* optional scaling of the product                  */
            if (alpha != 1.0) {
                for (long i = i0; i < i1; ++i) {
                    double *restrict cr = C + i * ldc + j0;
                    for (long j = 0; j < w; ++j)
                        cr[j] *= alpha;
                }
            }
        }
    }
}

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    /* No two input arrays overlap, which justifies the restrict
     * qualifiers used inside gemm(). */
    double       *restrict T  = tmp;
    const double *restrict RA = A;
    const double *restrict RB = B;
    const double *restrict RC = C;
    double       *restrict RD = D;

    /* tmp := alpha * (A * B) */
    gemm(ni, nj, nk, alpha, RA, nk, RB, nj, T, nj, 0.0);

    /* D := beta * D + tmp * C */
    gemm(ni, nl, nj, 1.0, T, nj, RC, nl, RD, nl, beta);
}
