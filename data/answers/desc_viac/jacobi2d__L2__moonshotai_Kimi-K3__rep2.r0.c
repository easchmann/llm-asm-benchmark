/* call-id: 148231 */

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Compute B interior from A */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                B[i * n + j] = 0.2 * (A[i * n + j]
                                    + A[i * n + (j - 1)]
                                    + A[i * n + (j + 1)]
                                    + A[(i + 1) * n + j]
                                    + A[(i - 1) * n + j]);
            }
        }
        /* Compute A interior from B */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                A[i * n + j] = 0.2 * (B[i * n + j]
                                    + B[i * n + (j - 1)]
                                    + B[i * n + (j + 1)]
                                    + B[(i + 1) * n + j]
                                    + B[(i - 1) * n + j]);
            }
        }
    }
}
