void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        /* Compute one interior update from A into B. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long p = (i * n + j) * n + 1;

                for (long k = 1; k < n - 1; ++k, ++p) {
                    const double center = a[p];

                    b[p] = center + 0.125 *
                        ((a[p + plane] - 2.0 * center + a[p - plane]) +
                         (a[p + n]     - 2.0 * center + a[p - n]) +
                         (a[p + 1]     - 2.0 * center + a[p - 1]));
                }
            }
        }

        /* Compute the corresponding update from B back into A. */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long p = (i * n + j) * n + 1;

                for (long k = 1; k < n - 1; ++k, ++p) {
                    const double center = b[p];

                    a[p] = center + 0.125 *
                        ((b[p + plane] - 2.0 * center + b[p - plane]) +
                         (b[p + n]     - 2.0 * center + b[p - n]) +
                         (b[p + 1]     - 2.0 * center + b[p - 1]));
                }
            }
        }
    }
}
