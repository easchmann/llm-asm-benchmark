void heat3d(long tsteps, long n, double *A, double *B)
{
    const long nn = n * n;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                for (long k = 1; k < n - 1; ++k) {
                    const long p = (i * n + j) * n + k;
                    const double c = A[p];

                    B[p] = c + 0.125 * (
                        (A[p - nn] - 2.0 * c + A[p + nn]) +
                        (A[p - n]  - 2.0 * c + A[p + n])  +
                        (A[p - 1]  - 2.0 * c + A[p + 1])
                    );
                }
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                for (long k = 1; k < n - 1; ++k) {
                    const long p = (i * n + j) * n + k;
                    const double c = B[p];

                    A[p] = c + 0.125 * (
                        (B[p - nn] - 2.0 * c + B[p + nn]) +
                        (B[p - n]  - 2.0 * c + B[p + n])  +
                        (B[p - 1]  - 2.0 * c + B[p + 1])
                    );
                }
            }
        }
    }
}
