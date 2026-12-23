/*
 * mm3 - three chained matrix products on row-major matrices
 *
 *      E = A * B      A: ni x nk,  B: nk x nj,  E: ni x nj
 *      F = C * D      C: nj x nm,  D: nm x nl,  F: nj x nl
 *      G = E * F      E: ni x nj,  F: nj x nl,  G: ni x nl
 *
 * All three products are evaluated by the same cache-blocked kernel.
 * The kernel keeps a tile of the result in cache and walks the inner
 * dimension with rank-1 updates, so that every inner loop is a contiguous
 * stream over one row of the right-hand factor and (up to) four rows of
 * the result; this is exactly the shape that GCC can vectorise without
 * reassociating floating point sums (the accumulation order over k is
 * unchanged, matching a naive reference implementation).
 *
 * E and F are inputs to the last product, therefore they survive until G
 * has been built; nothing afterwards needs them.
 */

#define MC 64    /* rows    of the result tile  */
#define KC 256   /* length  of the k tile       */
#define NC 128   /* columns of the result tile  */

/*
 * C[m x n] = A[m x k] * B[k x n], all row-major.
 */
static void matmul(long m, long n, long k,
                   double *restrict C,
                   const double *restrict A,
                   const double *restrict B)
{
    long i0, j0, kk, t, p, q;

    if (m <= 0 || n <= 0 || k <= 0) return;

    for (j0 = 0; j0 < n; j0 += NC) {
        long jb = n - j0;
        if (jb > NC) jb = NC;

        for (kk = 0; kk < k; kk += KC) {
            long kl = k - kk;
            if (kl > KC) kl = KC;

            /* B's tile is reused by all i0 blocks below. */
            for (i0 = 0; i0 < m; i0 += MC) {
                long ib = m - i0;
                if (ib > MC) ib = MC;

                double *restrict ctile = C + i0 * n + j0;

                if (kk == 0) {
                    for (p = 0; p < ib; ++p) {
                        double *restrict crow = ctile + p * n;
                        for (q = 0; q < jb; ++q) crow[q] = 0.0;
                    }
                }

                for (t = 0; t < kl; ++t) {
                    const double *restrict brow = B + (kk + t) * n + j0;

                    /* main micro-kernel: 4 result rows share one B row */
                    p = 0;
                    for (; p + 3 < ib; p += 4) {
                        double a0 = A[(i0 + p + 0) * k + kk + t];
                        double a1 = A[(i0 + p + 1) * k + kk + t];
                        double a2 = A[(i0 + p + 2) * k + kk + t];
                        double a3 = A[(i0 + p + 3) * k + kk + t];
                        double *restrict c0 = ctile + (p + 0) * n;
                        double *restrict c1 = ctile + (p + 1) * n;
                        double *restrict c2 = ctile + (p + 2) * n;
                        double *restrict c3 = ctile + (p + 3) * n;

                        for (q = 0; q < jb; ++q) {
                            double b = brow[q];
                            c0[q] += a0 * b;
                            c1[q] += a1 * b;
                            c2[q] += a2 * b;
                            c3[q] += a3 * b;
                        }
                    }

                    /* remaining rows of the tile */
                    for (; p < ib; ++p) {
                        double a = A[(i0 + p) * k + kk + t];
                        double *restrict crow = ctile + p * n;
                        for (q = 0; q < jb; ++q) crow[q] += a * brow[q];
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
    /* E = A * B  :  ni x nj = (ni x nk)(nk x nj) */
    matmul(ni, nj, nk, E, A, B);

    /* F = C * D  :  nj x nl = (nj x nm)(nm x nl) */
    matmul(nj, nl, nm, F, C, D);

    /* G = E * F  :  ni x nl = (ni x nj)(nj x nl) */
    matmul(ni, nl, nj, G, E, F);
}
