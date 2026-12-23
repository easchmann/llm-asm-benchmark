void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long t, i, j;

    for (t = 0; t < tsteps; t++) {
        /* A -> B sweep */
        for (i = 1; i < n - 1; i++) {
            const double *a_up  = A + (i - 1) * n;
            const double *a_mid = A + i * n;
            const double *a_dn  = A + (i + 1) * n;
            double *b_mid = B + i * n;
            for (j = 1; j < n - 1; j++) {
                b_mid[j] = 0.2 * (a_mid[j] + a_mid[j - 1] + a_mid[j + 1]
                                    + a_up[j] + a_dn[j]);
            }
        }

        /* B -> A sweep */
        for (i = 1; i < n - 1; i++) {
            const double *b_up  = B + (i - 1) * n;
            const double *b_mid = B + i * n;
            const double *b_dn  = B + (i + 1) * n;
            double *a_mid = A + i * n;
            for (j = 1; j < n - 1; j++) {
                a_mid[j] = 0.2 * (b_mid[j] + b_mid[j - 1] + b_mid[j + 1]
                                    + b_up[j] + b_dn[j]);
            }
        }
    }
}
