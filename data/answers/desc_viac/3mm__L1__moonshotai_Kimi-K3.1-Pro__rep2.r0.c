static void mm3_product(long m, long n, long p,
                        double *restrict c,
                        const double *restrict a,
                        const double *restrict b)
{
    const long ib = 32;
    const long jb = 64;
    const long kb = 64;

    for (long ii = 0; ii < m; ii += ib) {
        const long ie = (ii + ib < m) ? ii + ib : m;

        for (long jj = 0; jj < p; jj += jb) {
            const long je = (jj + jb < p) ? jj + jb : p;
            const long width = je - jj;

            for (long i = ii; i < ie; ++i) {
                double *cr = c + i * p + jj;
                for (long j = 0; j < width; ++j)
                    cr[j] = 0.0;
            }

            for (long kk = 0; kk < n; kk += kb) {
                const long ke = (kk + kb < n) ? kk + kb : n;
                long k = kk;

                for (; k + 1 < ke; k += 2) {
                    const double *b0 = b + k * p + jj;
                    const double *b1 = b + (k + 1) * p + jj;
                    long i = ii;

                    for (; i + 3 < ie; i += 4) {
                        const double *ar0 = a + i * n;
                        const double *ar1 = a + (i + 1) * n;
                        const double *ar2 = a + (i + 2) * n;
                        const double *ar3 = a + (i + 3) * n;

                        double *c0 = c + i * p + jj;
                        double *c1 = c + (i + 1) * p + jj;
                        double *c2 = c + (i + 2) * p + jj;
                        double *c3 = c + (i + 3) * p + jj;

                        const double x00 = ar0[k];
                        const double x01 = ar0[k + 1];
                        const double x10 = ar1[k];
                        const double x11 = ar1[k + 1];
                        const double x20 = ar2[k];
                        const double x21 = ar2[k + 1];
                        const double x30 = ar3[k];
                        const double x31 = ar3[k + 1];

                        for (long j = 0; j < width; ++j) {
                            double t0 = c0[j];
                            double t1 = c1[j];
                            double t2 = c2[j];
                            double t3 = c3[j];
                            double v = b0[j];

                            t0 += x00 * v;
                            t1 += x10 * v;
                            t2 += x20 * v;
                            t3 += x30 * v;

                            v = b1[j];
                            t0 += x01 * v;
                            t1 += x11 * v;
                            t2 += x21 * v;
                            t3 += x31 * v;

                            c0[j] = t0;
                            c1[j] = t1;
                            c2[j] = t2;
                            c3[j] = t3;
                        }
                    }

                    for (; i < ie; ++i) {
                        const double *ar = a + i * n;
                        double *cr = c + i * p + jj;
                        const double x0 = ar[k];
                        const double x1 = ar[k + 1];

                        for (long j = 0; j < width; ++j) {
                            double t = cr[j];
                            t += x0 * b0[j];
                            t += x1 * b1[j];
                            cr[j] = t;
                        }
                    }
                }

                if (k < ke) {
                    const double *br = b + k * p + jj;

                    for (long i = ii; i < ie; ++i) {
                        const double av = a[i * n + k];
                        double *cr = c + i * p + jj;

                        for (long j = 0; j < width; ++j)
                            cr[j] += av * br[j];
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
    mm3_product(ni, nk, nj, E, A, B);
    mm3_product(nj, nm, nl, F, C, D);
    mm3_product(ni, nj, nl, G, E, F);
}
