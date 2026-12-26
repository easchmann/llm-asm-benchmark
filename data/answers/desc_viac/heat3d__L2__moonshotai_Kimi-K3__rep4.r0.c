void heat3d(long tsteps, long n, double *A, double *B)
{
    const long nn = n * n;

    for (long t = 0; t < tsteps; t++) {

        /* Update B from A on the interior. */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= n - 2; k++) {
                    long idx = base + k;
                    double c = A[idx];
                    double Di = A[idx + nn] - 2.0 * c + A[idx - nn];
                    double Dj = A[idx + n ] - 2.0 * c + A[idx - n ];
                    double Dk = A[idx + 1 ] - 2.0 * c + A[idx - 1 ];
                    B[idx] = c + 0.125 * (Di + Dj + Dk);
                }
            }
        }

        /* Update A from B on the interior. */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k <= n - 2; k++) {
                    long idx = base + k;
                    double c = B[idx];
                    double Di = B[idx + nn] - 2.0 * c + B[idx - nn];
                    double Dj = B[idx + n ] - 2.0 * c + B[idx - n ];
                    double Dk = B[idx + 1 ] - 2.0 * c + B[idx - 1 ];
                    A[idx] = c + 0.125 * (Di + Dj + Dk);
                }
            }
        }
    }
}
