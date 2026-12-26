void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            const long row = i * n;
            const long above = row - n;
            const long below = row + n;

            for (long j = 1; j < n - 1; ++j) {
                const long k = row + j;
                B[k] = 0.2 * (A[k] + A[k - 1] + A[k + 1]
                              + A[below + j] + A[above + j]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            const long row = i * n;
            const long above = row - n;
            const long below = row + n;

            for (long j = 1; j < n - 1; ++j) {
                const long k = row + j;
                A[k] = 0.2 * (B[k] + B[k - 1] + B[k + 1]
                              + B[below + j] + B[above + j]);
            }
        }
    }
}
