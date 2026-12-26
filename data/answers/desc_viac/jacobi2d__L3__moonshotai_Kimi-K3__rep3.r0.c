void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* A -> B */
        for (long i = 1; i <= n - 2; i++) {
            const double *a_up  = A + (i - 1) * n;
            const double *a_row = A + i * n;
            const double *a_dn  = A + (i + 1) * n;
            double *b_row = B + i * n;
            for (long j = 1; j <= n - 2; j++) {
                b_row[j] = 0.2 * (a_row[j]
                                + a_up[j]
                                + a_dn[j]
                                + a_row[j - 1]
                                + a_row[j + 1]);
            }
        }
        /* B -> A */
        for (long i = 1; i <= n - 2; i++) {
            const double *b_up  = B + (i - 1) * n;
            const double *b_row = B + i * n;
            const double *b_dn  = B + (i + 1) * n;
            double *a_row = A + i * n;
            for (long j = 1; j <= n - 2; j++) {
                a_row[j] = 0.2 * (b_row[j]
                                + b_up[j]
                                + b_dn[j]
                                + b_row[j - 1]
                                + b_row[j + 1]);
            }
        }
    }
}
