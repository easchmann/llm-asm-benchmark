static void matmul(long m, long n, long p,
                   double *restrict c,
                   const double *restrict a,
                   const double *restrict b)
{
    const long block_j = 256;
    const long full_rows = m - m % 4;
    long i = 0;

    /* Four rows at a time reuse each element of B and leave the
       innermost loop suitable for compiler vectorization. */
    for (; i < full_rows; i += 4) {
        const double *a0 = a + i * p;
        const double *a1 = a0 + p;
        const double *a2 = a1 + p;
        const double *a3 = a2 + p;
        double *c0 = c + i * n;
        double *c1 = c0 + n;
        double *c2 = c1 + n;
        double *c3 = c2 + n;

        for (long j0 = 0; j0 < n; j0 += block_j) {
            long width = n - j0;
            if (width > block_j)
                width = block_j;

            double *d0 = c0 + j0;
            double *d1 = c1 + j0;
            double *d2 = c2 + j0;
            double *d3 = c3 + j0;
            const double *bk = b + j0;
            const double av0 = a0[0];
            const double av1 = a1[0];
            const double av2 = a2[0];
            const double av3 = a3[0];

            for (long j = 0; j < width; ++j) {
                const double bv = bk[j];
                d0[j] = av0 * bv;
                d1[j] = av1 * bv;
                d2[j] = av2 * bv;
                d3[j] = av3 * bv;
            }

            for (long k = 1; k < p; ++k) {
                bk = b + k * n + j0;
                const double a0k = a0[k];
                const double a1k = a1[k];
                const double a2k = a2[k];
                const double a3k = a3[k];

                for (long j = 0; j < width; ++j) {
                    const double bv = bk[j];
                    d0[j] += a0k * bv;
                    d1[j] += a1k * bv;
                    d2[j] += a2k * bv;
                    d3[j] += a3k * bv;
                }
            }
        }
    }

    /* Handle the remaining rows. */
    for (; i < m; ++i) {
        const double *arow = a + i * p;
        double *crow = c + i * n;

        for (long j0 = 0; j0 < n; j0 += block_j) {
            long width = n - j0;
            if (width > block_j)
                width = block_j;

            double *dst = crow + j0;
            const double *bk = b + j0;
            const double av = arow[0];

            for (long j = 0; j < width; ++j)
                dst[j] = av * bk[j];

            for (long k = 1; k < p; ++k) {
                bk = b + k * n + j0;
                const double ak = arow[k];

                for (long j = 0; j < width; ++j)
                    dst[j] += ak * bk[j];
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
         const double *A, const double *B, double *F, const double *C,
         const double *D, double *G)
{
    matmul(ni, nj, nk, E, A, B);
    matmul(nj, nl, nm, F, C, D);
    matmul(ni, nl, nj, G, E, F);
}
