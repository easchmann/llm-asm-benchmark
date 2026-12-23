void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double di = A[idx + n2] - 2.0 * A[idx] + A[idx - n2];
                    double dj = A[idx + n]  - 2.0 * A[idx] + A[idx - n];
                    double dk = A[idx + 1]  - 2.0 * A[idx] + A[idx - 1];
                    B[idx] = A[idx] + 0.125 * (di + dj + dk);
                }
            }
        }
        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double di = B[idx + n2] - 2.0 * B[idx] + B[idx - n2];
                    double dj = B[idx + n]  - 2.0 * B[idx] + B[idx - n];
                    double dk = B[idx + 1]  - 2.0 * B[idx] + B[idx - 1];
                    A[idx] = B[idx] + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
