/*
 * mm3.c
 *
 *   E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
 *   F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
 *   G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
 *
 * All matrices are row-major.  The three products are computed by one blocked
 * "ikj" kernel: for a small tile of the destination the loop over k is kept
 * outermost, so a row-tile of the right-hand operand is re-used by every row of
 * the left-hand tile while it sits in L1, and the destination tile (which must
 * be touched again for every k) stays in L1 for the whole sweep over k.
 *
 * Each output element is accumulated in exactly the order k = 0, 1, 2, ...
 * of the naive triple loop (the running sum is simply kept in memory in between
 * adds, which is exact), so the results agree with the reference computation.
 */

#define MB 32   /* rows    of a destination tile */
#define NB 64   /* columns of a destination tile */

static void matmul(long M, long N, long K,
                   double * restrict C,
                   const double * restrict A,
                   const double * restrict B)
{
    long i, j, k, ii, jj, iend, jend, jlen;

    /* C <- 0.0 */
    for (i = 0; i < M; ++i) {
        double * crow = C + i * N;
        for (j = 0; j < N; ++j)
            crow[j] = 0.0;
    }

    for (ii = 0; ii < M; ii += MB) {
        iend = ii + MB;
        if (iend > M) iend = M;

        for (jj = 0; jj < N; jj += NB) {
            jend = jj + NB;
            if (jend > N) jend = N;
            jlen = jend - jj;

            for (k = 0; k < K; ++k) {
                const double * brow = B + k * N + jj;

                for (i = ii; i < iend; ++i) {
                    double * crow = C + i * N + jj;
                    const double a = A[i * K + k];

                    for (j = 0; j < jlen; ++j)
                        crow[j] += a * brow[j];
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
    matmul(ni, nj, nk, E, A, B);   /* E = A * B */
    matmul(nj, nl, nm, F, C, D);   /* F = C * D */
    matmul(ni, nl, nj, G, E, F);   /* G = E * F */
}
