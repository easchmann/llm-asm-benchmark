static void mm3_multiply(long n, long p, long q,
                         double *restrict out,
                         const double *restrict left,
                         const double *restrict right)
{
    /* out (n x q) = left (n x p) * right (p x q). */
    for (long i = 0; i < n; ++i) {
        double *row = out + i * q;
        for (long j = 0; j < q; ++j)
            row[j] = 0.0;
    }

    /* Cache blocking; the innermost loop is contiguous and vectorizable. */
    for (long ii = 0; ii < n; ii += 32) {
        long iend = ii + 32;
        if (iend > n)
            iend = n;

        for (long jj = 0; jj < q; jj += 64) {
            long jend = jj + 64;
            if (jend > q)
                jend = q;
            const long width = jend - jj;

            for (long kk = 0; kk < p; kk += 64) {
                long kend = kk + 64;
                if (kend > p)
                    kend = p;

                for (long k = kk; k < kend; ++k) {
                    const double *src = right + k * q + jj;

                    for (long i = ii; i < iend; ++i) {
                        const double factor = left[i * p + k];
                        double *dst = out + i * q + jj;

                        for (long j = 0; j < width; ++j)
                            dst[j] += factor * src[j];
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
    mm3_multiply(ni, nk, nj, E, A, B);
    mm3_multiply(nj, nm, nl, F, C, D);
    mm3_multiply(ni, nj, nl, G, E, F);
}
