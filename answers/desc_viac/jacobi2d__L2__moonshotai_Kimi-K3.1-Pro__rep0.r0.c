void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long ij = i * n + j;
                B[ij] = 0.2 * (A[ij]
                              + A[ij - 1]
                              + A[ij + 1]
                              + A[ij + n]
                              + A[ij - n]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                const long ij = i * n + j;
                A[ij] = 0.2 * (B[ij]
                              + B[ij - 1]
                              + B[ij + 1]
                              + B[ij + n]
                              + B[ij - n]);
            }
        }
    }
}
