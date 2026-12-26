void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long k = i * n + j;
                B[k] = 0.2 * (A[k] + A[k - 1] + A[k + 1]
                              + A[k - n] + A[k + n]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long k = i * n + j;
                A[k] = 0.2 * (B[k] + B[k - 1] + B[k + 1]
                              + B[k - n] + B[k + n]);
            }
        }
    }
}
