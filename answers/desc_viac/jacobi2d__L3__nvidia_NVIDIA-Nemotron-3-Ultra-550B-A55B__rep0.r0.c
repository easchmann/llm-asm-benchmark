void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; ++t) {
        /* Update B from A */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long idx = i * n + j;
                B[idx] = 0.2 * (A[idx] +
                                 A[(i - 1) * n + j] +
                                 A[(i + 1) * n + j] +
                                 A[i * n + (j - 1)] +
                                 A[i * n + (j + 1)]);
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long idx = i * n + j;
                A[idx] = 0.2 * (B[idx] +
                                 B[(i - 1) * n + j] +
                                 B[(i + 1) * n + j] +
                                 B[i * n + (j - 1)] +
                                 B[i * n + (j + 1)]);
            }
        }
    }
}
