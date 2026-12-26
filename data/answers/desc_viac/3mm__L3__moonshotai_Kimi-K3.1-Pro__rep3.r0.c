static void mm3_multiply(long m, long n, long p,
                         double *restrict c,
                         const double *restrict a,
                         const double *restrict b)
{
    /* c is m x n, a is m x p, and b is p x n. */
    for (long i = 0; i < m; ++i) {
        double *crow = c + i * n;
        for (long j = 0; j < n; ++j)
            crow[j] = 0.0;
    }

    /* Cache-blocked i-k-j traversal, with a contiguous innermost loop. */
    for (long ii = 0; ii < m; ii += 32) {
        const long iend = (m - ii < 32) ? m : ii + 32;

        for (long jj = 0; jj < n; jj += 64) {
            const long jend = (n - jj < 64) ? n : jj + 64;

            for (long kk = 0; kk < p; kk += 32) {
                const long kend = (p - kk < 32) ? p : kk + 32;

                for (long i = ii; i < iend; ++i) {
                    double *crow = c + i * n;
                    const double *arow = a + i * p;

                    for (long k = kk; k < kend; ++k) {
                        const double aik = arow[k];
                        const double *brow = b + k * n;

                        for (long j = jj; j < jend; ++j)
                            crow[j] += aik * brow[j];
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
    mm3_multiply(ni, nj, nk, E, A, B);
    mm3_multiply(nj, nl, nm, F, C, D);
    mm3_multiply(ni, nl, nj, G, E, F);
}
