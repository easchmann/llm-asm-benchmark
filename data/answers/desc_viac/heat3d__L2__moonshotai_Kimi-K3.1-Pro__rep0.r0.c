void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        /* Compute the interior of B from A. */
        for (long i = 1; i < last; ++i) {
            for (long j = 1; j < last; ++j) {
                const long base = i * plane + j * n;

                for (long k = 1; k < last; ++k) {
                    const long p = base + k;
                    const double c = A[p];

                    B[p] = 0.125 * (
                        A[p + plane] - 2.0 * c + A[p - plane]
                      + A[p + n]     - 2.0 * c + A[p - n]
                      + A[p + 1]     - 2.0 * c + A[p - 1]
                    ) + c;
                }
            }
        }

        /* Compute the interior of A from the newly completed B. */
        for (long i = 1; i < last; ++i) {
            for (long j = 1; j < last; ++j) {
                const long base = i * plane + j * n;

                for (long k = 1; k < last; ++k) {
                    const long p = base + k;
                    const double c = B[p];

                    A[p] = 0.125 * (
                        B[p + plane] - 2.0 * c + B[p - plane]
                      + B[p + n]     - 2.0 * c + B[p - n]
                      + B[p + 1]     - 2.0 * c + B[p - 1]
                    ) + c;
                }
            }
        }
    }
}
