void heat3d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = A[idx];
                    double sum = A[idx + n * n] + A[idx - n * n]
                               + A[idx + n] + A[idx - n]
                               + A[idx + 1] + A[idx - 1];
                    B[idx] = 0.25 * center + 0.125 * sum;
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                long base = (i * n + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double center = B[idx];
                    double sum = B[idx + n * n] + B[idx - n * n]
                               + B[idx + n] + B[idx - n]
                               + B[idx + 1] + B[idx - 1];
                    A[idx] = 0.25 * center + 0.125 * sum;
                }
            }
        }
    }
}
