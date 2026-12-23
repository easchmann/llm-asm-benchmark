static void multiply(long m, long p, long n,
                     double *restrict out,
                     const double *restrict left,
                     const double *restrict right)
{
    const long row_block = 32;
    const long col_block = 64;
    const long inner_block = 64;

    for (long i = 0; i < m; ++i) {
        double *out_row = out + i * n;
        for (long j = 0; j < n; ++j)
            out_row[j] = 0.0;
    }

    /* Cache-blocked multiplication.  For each output element, the
       contributions are still accumulated in increasing k order. */
    for (long ii = 0; ii < m; ii += row_block) {
        long i_end = ii + row_block;
        if (i_end > m)
            i_end = m;

        for (long jj = 0; jj < n; jj += col_block) {
            long width = n - jj;
            if (width > col_block)
                width = col_block;

            for (long kk = 0; kk < p; kk += inner_block) {
                long k_end = kk + inner_block;
                if (k_end > p)
                    k_end = p;

                for (long k = kk; k < k_end; ++k) {
                    const double *restrict right_row =
                        right + k * n + jj;

                    for (long i = ii; i < i_end; ++i) {
                        const double value = left[i * p + k];
                        double *restrict out_row = out + i * n + jj;

                        for (long j = 0; j < width; ++j)
                            out_row[j] += value * right_row[j];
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
    multiply(ni, nk, nj, E, A, B);  /* E = A B */
    multiply(nj, nm, nl, F, C, D);  /* F = C D */
    multiply(ni, nj, nl, G, E, F);  /* G = E F */
}
