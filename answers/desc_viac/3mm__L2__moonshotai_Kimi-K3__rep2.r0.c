/*
 * mm3: G = (A B)(C D)
 *
 *   A is ni x nk, B is nk x nj, C is nj x nm, D is nm x nl,
 *   E is ni x nj, F is nj x nl, G is ni x nl (row-major).
 *
 * E and F are used as scratch for the intermediate products A B and C D.
 *
 * The matrix multiply uses 64x64x64 cache blocking with a 4-row
 * micro-kernel; the innermost loop is written so that GCC's
 * auto-vectorizer can handle it (no intrinsics, no inline asm).
 */

static void matmul(long m, long n, long k,
                   double *restrict C,
                   const double *restrict A,
                   const double *restrict B)
{
    enum { BS = 64 };

    /* C = 0 */
    for (long i = 0; i < m * n; ++i)
        C[i] = 0.0;

    for (long i0 = 0; i0 < m; i0 += BS) {
        const long ie = (i0 + BS < m) ? i0 + BS : m;
        for (long j0 = 0; j0 < n; j0 += BS) {
            const long jlen = ((j0 + BS < n) ? j0 + BS : n) - j0;
            for (long k0 = 0; k0 < k; k0 += BS) {
                const long ke = (k0 + BS < k) ? k0 + BS : k;

                long i = i0;
                /* 4 rows at a time: reuse each loaded B row for 4 C rows */
                for (; i + 4 <= ie; i += 4) {
                    double *c0 = C + i * n + j0;
                    double *c1 = c0 + n;
                    double *c2 = c1 + n;
                    double *c3 = c2 + n;
                    const double *a0 = A + i * k;
                    const double *a1 = a0 + k;
                    const double *a2 = a1 + k;
                    const double *a3 = a2 + k;
                    for (long kk = k0; kk < ke; ++kk) {
                        const double *brow = B + kk * n + j0;
                        const double av0 = a0[kk];
                        const double av1 = a1[kk];
                        const double av2 = a2[kk];
                        const double av3 = a3[kk];
                        for (long j = 0; j < jlen; ++j) {
                            const double bv = brow[j];
                            c0[j] += av0 * bv;
                            c1[j] += av1 * bv;
                            c2[j] += av2 * bv;
                            c3[j] += av3 * bv;
                        }
                    }
                }
                /* remaining rows */
                for (; i < ie; ++i) {
                    double *c0 = C + i * n + j0;
                    const double *a0 = A + i * k;
                    for (long kk = k0; kk < ke; ++kk) {
                        const double av = a0[kk];
                        const double *brow = B + kk * n + j0;
                        for (long j = 0; j < jlen; ++j)
                            c0[j] += av * brow[j];
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    matmul(ni, nj, nk, E, A, B); /* E = A B */
    matmul(nj, nl, nm, F, C, D); /* F = C D */
    matmul(ni, nl, nj, G, E, F); /* G = E F */
}
