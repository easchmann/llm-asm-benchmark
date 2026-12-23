void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, step;
    long n2 = n * n;
    const double factor = 0.125;

    for (step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double a_ijk = A[idx];
                    B[idx] = a_ijk
                        + factor * (A[idx + n2] - 2.0 * a_ijk + A[idx - n2])
                        + factor * (A[idx + n]  - 2.0 * a_ijk + A[idx - n])
                        + factor * (A[idx + 1]  - 2.0 * a_ijk + A[idx - 1]);
                }
            }
        }

        /* Update A from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double b_ijk = B[idx];
                    A[idx] = b_ijk
                        + factor * (B[idx + n2] - 2.0 * b_ijk + B[idx - n2])
                        + factor * (B[idx + n]  - 2.0 * b_ijk + B[idx - n])
                        + factor * (B[idx + 1]  - 2.0 * b_ijk + B[idx - 1]);
                }
            }
        }
    }
}
