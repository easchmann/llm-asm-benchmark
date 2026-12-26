void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are stated not to overlap, so restrict-qualified local
       pointers let the compiler hoist loads and vectorize safely. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        /* B interior <- stencil of A */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict a_up   = a + (i - 1) * n;
            const double *restrict a_mid  = a + i * n;
            const double *restrict a_down = a + (i + 1) * n;
            double *restrict b_row = b + i * n;
            for (long j = 1; j < n - 1; ++j) {
                b_row[j] = 0.2 * (a_mid[j]
                                + a_mid[j - 1]
                                + a_mid[j + 1]
                                + a_up[j]
                                + a_down[j]);
            }
        }
        /* A interior <- stencil of B */
        for (long i = 1; i < n - 1; ++i) {
            const double *restrict b_up   = b + (i - 1) * n;
            const double *restrict b_mid  = b + i * n;
            const double *restrict b_down = b + (i + 1) * n;
            double *restrict a_row = a + i * n;
            for (long j = 1; j < n - 1; ++j) {
                a_row[j] = 0.2 * (b_mid[j]
                                + b_mid[j - 1]
                                + b_mid[j + 1]
                                + b_up[j]
                                + b_down[j]);
            }
        }
    }
}
