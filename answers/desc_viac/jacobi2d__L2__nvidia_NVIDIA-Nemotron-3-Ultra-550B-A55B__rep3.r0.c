void jacobi2d(long tsteps, long n, double *A, double *B) {
    const double factor = 0.2;
    for (long t = 0; t < tsteps; ++t) {
        // Compute B from A
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                double sum = A[i * n + j] +
                             A[i * n + j - 1] +
                             A[i * n + j + 1] +
                             A[(i + 1) * n + j] +
                             A[(i - 1) * n + j];
                B[i * n + j] = factor * sum;
            }
        }
        // Compute A from B
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                double sum = B[i * n + j] +
                             B[i * n + j - 1] +
                             B[i * n + j + 1] +
                             B[(i + 1) * n + j] +
                             B[(i - 1) * n + j];
                A[i * n + j] = factor * sum;
            }
        }
    }
}
