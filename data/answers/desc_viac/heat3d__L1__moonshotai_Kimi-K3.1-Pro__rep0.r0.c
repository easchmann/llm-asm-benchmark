void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long row = (i * n + j) * n;

                for (long k = 1; k < n - 1; ++k) {
                    const long p = row + k;
                    const double center = A[p];

                    B[p] = center
                         + 0.125 * (A[p + plane] - 2.0 * center
                                    + A[p - plane])
                         + 0.125 * (A[p + n] - 2.0 * center
                                    + A[p - n])
                         + 0.125 * (A[p + 1] - 2.0 * center
                                    + A[p - 1]);
                }
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long row = (i * n + j) * n;

                for (long k = 1; k < n - 1; ++k) {
                    const long p = row + k;
                    const double center = B[p];

                    A[p] = center
                         + 0.125 * (B[p + plane] - 2.0 * center
                                    + B[p - plane])
                         + 0.125 * (B[p + n] - 2.0 * center
                                    + B[p - n])
                         + 0.125 * (B[p + 1] - 2.0 * center
                                    + B[p - 1]);
                }
            }
        }
    }
}
