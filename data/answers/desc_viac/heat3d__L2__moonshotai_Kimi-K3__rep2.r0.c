void heat3d(long tsteps, long n, double *A, double *B)
{
    long nn = n * n;   /* stride between i-planes */

    for (long t = 0; t < tsteps; t++) {

        /* B = A + 0.125 * (D_i A + D_j A + D_k A) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= n - 2; k++) {
                    long idx = base + k;
                    B[idx] = 0.125 * (A[idx + nn] - 2.0 * A[idx] + A[idx - nn])
                           + 0.125 * (A[idx + n ] - 2.0 * A[idx] + A[idx - n ])
                           + 0.125 * (A[idx + 1 ] - 2.0 * A[idx] + A[idx - 1 ])
                           + A[idx];
                }
            }
        }

        /* A = B + 0.125 * (D_i B + D_j B + D_k B) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= n - 2; k++) {
                    long idx = base + k;
                    A[idx] = 0.125 * (B[idx + nn] - 2.0 * B[idx] + B[idx - nn])
                           + 0.125 * (B[idx + n ] - 2.0 * B[idx] + B[idx - n ])
                           + 0.125 * (B[idx + 1 ] - 2.0 * B[idx] + B[idx - 1 ])
                           + B[idx];
                }
            }
        }
    }
}
