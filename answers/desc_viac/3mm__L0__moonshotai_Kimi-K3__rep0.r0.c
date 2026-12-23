/*
 * mm3 -- chained matrix multiplication:
 *
 *      E = A * B        (ni x nj)
 *      F = C * D        (nj x nl)
 *      G = E * F        (ni x nl)
 *
 * All matrices are stored row-major.
 *
 * Each product is computed with a cache-blocked i/k/j scheme.  Because
 * i is outermost and j is innermost, every element of the result still
 * accumulates its products in strictly increasing order of k, so the
 * values match the plain ijk nest (up to the compiler's use of fused
 * multiply-add), while the innermost loop walks contiguous memory and
 * auto-vectorises.  No non-standard extensions are used.
 *
 * C11, no library headers required.
 */

static void matmul(long m, long n, long p,
                   double *restrict O,
                   const double *restrict X,
                   const double *restrict Y)
{
    /* O (m x n) = X (m x p) * Y (p x n) */

    /* Tile sizes: one O/X/Y working set fits comfortably in L2. */
    const long BI = 128;
    const long BJ = 256;
    const long BK = 128;

    /* Zero the result. */
    for (long i = 0; i < m; ++i) {
        double *restrict orow = O + i * n;
        for (long j = 0; j < n; ++j)
            orow[j] = 0.0;
    }

    for (long jj = 0; jj < n; jj += BJ) {
        const long je = (jj + BJ < n) ? jj + BJ : n;
        for (long ii = 0; ii < m; ii += BI) {
            const long ie = (ii + BI < m) ? ii + BI : m;
            for (long kk = 0; kk < p; kk += BK) {
                const long ke = (kk + BK < p) ? kk + BK : p;

                long i = ii;

                /* Two rows at a time so each Y element feeds 2 MACs. */
                for (; i + 2 <= ie; i += 2) {
                    double *restrict o0 = O + i * n;
                    double *restrict o1 = o0 + n;
                    const double *restrict x0 = X + i * p;
                    const double *restrict x1 = x0 + p;

                    long k = kk;
                    /* Unroll k by 4 to cut down O load/store traffic. */
                    for (; k + 4 <= ke; k += 4) {
                        const double a00 = x0[k    ];
                        const double a01 = x0[k + 1];
                        const double a02 = x0[k + 2];
                        const double a03 = x0[k + 3];
                        const double a10 = x1[k    ];
                        const double a11 = x1[k + 1];
                        const double a12 = x1[k + 2];
                        const double a13 = x1[k + 3];
                        const double *restrict y0 = Y + k * n;
                        const double *restrict y1 = y0 + n;
                        const double *restrict y2 = y1 + n;
                        const double *restrict y3 = y2 + n;

                        for (long j = jj; j < je; ++j) {
                            double s0 = o0[j];
                            double s1 = o1[j];
                            s0 += a00 * y0[j];
                            s1 += a10 * y0[j];
                            s0 += a01 * y1[j];
                            s1 += a11 * y1[j];
                            s0 += a02 * y2[j];
                            s1 += a12 * y2[j];
                            s0 += a03 * y3[j];
                            s1 += a13 * y3[j];
                            o0[j] = s0;
                            o1[j] = s1;
                        }
                    }
                    for (; k < ke; ++k) {
                        const double a0 = x0[k];
                        const double a1 = x1[k];
                        const double *restrict y0 = Y + k * n;
                        for (long j = jj; j < je; ++j) {
                            o0[j] += a0 * y0[j];
                            o1[j] += a1 * y0[j];
                        }
                    }
                }

                /* Leftover single row when (ie - ii) is odd. */
                for (; i < ie; ++i) {
                    double *restrict o0 = O + i * n;
                    const double *restrict x0 = X + i * p;
                    for (long k = kk; k < ke; ++k) {
                        const double a0 = x0[k];
                        const double *restrict y0 = Y + k * n;
                        for (long j = jj; j < je; ++j)
                            o0[j] += a0 * y0[j];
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
    matmul(ni, nj, nk, E, A, B);   /* E = A * B */
    matmul(nj, nl, nm, F, C, D);   /* F = C * D */
    matmul(ni, nl, nj, G, E, F);   /* G = E * F */
}
