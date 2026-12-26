void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;

    for (long t = 0; t < tsteps; ++t) {
        /* Compute the interior of B from A. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long p = (i * n + j) * n + 1;

                for (long k = 1; k < n - 1; ++k, ++p) {
                    const double center = A[p];
                    const double laplacian =
                        A[p + plane] - 2.0 * center + A[p - plane]
                        + A[p + n] - 2.0 * center + A[p - n]
                        + A[p + 1] - 2.0 * center + A[p - 1];

                    B[p] = center + 0.125 * laplacian;
                }
            }
        }

        /* Compute the interior of A from B. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long p = (i * n + j) * n + 1;

                for (long k = 1; k < n - 1; ++k, ++p) {
                    const double center = B[p];
                    const double laplacian =
                        B[p + plane] - 2.0 * center + B[p - plane]
                        + B[p + n] - 2.0 * center + B[p - n]
                        + B[p + 1] - 2.0 * center + B[p - 1];

                    A[p] = center + 0.125 * laplacian;
                }
            }
        }
    }
}
