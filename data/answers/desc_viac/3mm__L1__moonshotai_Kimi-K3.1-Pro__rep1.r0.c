static void multiply(long n, long m, long p,
                     double *restrict c,
                     const double *restrict a,
                     const double *restrict b)
{
    /* c is n by p, a is n by m, and b is m by p. */
    for (long i = 0; i < n; ++i) {
        double *ci = c + i * p;
        for (long j = 0; j < p; ++j)
            ci[j] = 0.0;
    }

    /* Cache-blocked i-k-j traversal keeps the innermost accesses contiguous. */
    for (long ii = 0; ii < n; ii += 32) {
        long ie = ii + 32;
        if (ie > n)
            ie = n;

        for (long kk = 0; kk < m; kk += 64) {
            long ke = kk + 64;
            if (ke > m)
                ke = m;

            for (long jj = 0; jj < p; jj += 64) {
                long je = jj + 64;
                if (je > p)
                    je = p;

                for (long i = ii; i < ie; ++i) {
                    double *ci = c + i * p;
                    const double *ai = a + i * m;

                    for (long k = kk; k < ke; ++k) {
                        const double aik = ai[k];
                        const double *bk = b + k * p;

                        for (long j = jj; j < je; ++j)
                            ci[j] += aik * bk[j];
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
    multiply(ni, nk, nj, E, A, B);
    multiply(nj, nm, nl, F, C, D);
    multiply(ni, nj, nl, G, E, F);
}
