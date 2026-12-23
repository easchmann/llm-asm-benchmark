static void matmul(long n, long k, long m,
                   double *restrict out,
                   const double *restrict lhs,
                   const double *restrict rhs)
{
    const long ib = 64;
    const long kb = 64;
    const long jb = 256;

    for (long i = 0; i < n; ++i) {
        double *row = out + i * m;
        for (long j = 0; j < m; ++j)
            row[j] = 0.0;
    }

    for (long ii = 0; ii < n; ii += ib) {
        long ie = ii + ib;
        if (ie > n)
            ie = n;

        for (long jj = 0; jj < m; jj += jb) {
            long je = jj + jb;
            if (je > m)
                je = m;

            for (long kk = 0; kk < k; kk += kb) {
                long ke = kk + kb;
                if (ke > k)
                    ke = k;

                for (long i = ii; i < ie; ++i) {
                    const double *arow = lhs + i * k;
                    double *orow = out + i * m;

                    for (long p = kk; p < ke; ++p) {
                        const double a = arow[p];
                        const double *brow = rhs + p * m;

                        for (long j = jj; j < je; ++j)
                            orow[j] += a * brow[j];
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
    matmul(ni, nk, nj, E, A, B);
    matmul(nj, nm, nl, F, C, D);
    matmul(ni, nj, nl, G, E, F);
}
