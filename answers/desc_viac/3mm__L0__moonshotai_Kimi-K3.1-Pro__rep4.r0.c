static void mm3_multiply(long n, long m, long p,
                         double *restrict c,
                         const double *restrict a,
                         const double *restrict b)
{
    enum { ROW_BLOCK = 64, COL_BLOCK = 128, INNER_BLOCK = 64 };

    for (long i = 0; i < n; ++i) {
        double *row = c + i * p;
        for (long j = 0; j < p; ++j)
            row[j] = 0.0;
    }

    for (long ib = 0; ib < n; ib += ROW_BLOCK) {
        long ie = ib + ROW_BLOCK;
        if (ie > n)
            ie = n;

        for (long jb = 0; jb < p; jb += COL_BLOCK) {
            long je = jb + COL_BLOCK;
            if (je > p)
                je = p;

            for (long kb = 0; kb < m; kb += INNER_BLOCK) {
                long ke = kb + INNER_BLOCK;
                if (ke > m)
                    ke = m;

                long i = ib;
                for (; ie - i >= 4; i += 4) {
                    const double *ar0 = a + i * m;
                    const double *ar1 = ar0 + m;
                    const double *ar2 = ar1 + m;
                    const double *ar3 = ar2 + m;

                    double *restrict cr0 = c + i * p;
                    double *restrict cr1 = cr0 + p;
                    double *restrict cr2 = cr1 + p;
                    double *restrict cr3 = cr2 + p;

                    for (long k = kb; k < ke; ++k) {
                        const double av0 = ar0[k];
                        const double av1 = ar1[k];
                        const double av2 = ar2[k];
                        const double av3 = ar3[k];
                        const double *br = b + k * p;

                        for (long j = jb; j < je; ++j) {
                            const double bv = br[j];
                            cr0[j] += av0 * bv;
                            cr1[j] += av1 * bv;
                            cr2[j] += av2 * bv;
                            cr3[j] += av3 * bv;
                        }
                    }
                }

                for (; i < ie; ++i) {
                    const double *ar = a + i * m;
                    double *restrict cr = c + i * p;

                    for (long k = kb; k < ke; ++k) {
                        const double av = ar[k];
                        const double *br = b + k * p;

                        for (long j = jb; j < je; ++j)
                            cr[j] += av * br[j];
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    mm3_multiply(ni, nk, nj, E, A, B);
    mm3_multiply(nj, nm, nl, F, C, D);
    mm3_multiply(ni, nj, nl, G, E, F);
}
