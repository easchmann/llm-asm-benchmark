void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                double center = A[i * n + j];
                double up     = A[(i - 1) * n + j];
                double down   = A[(i + 1) * n + j];
                double left   = A[i * n + (j - 1)];
                double right  = A[i * n + (j + 1)];
                B[i * n + j] = 0.2 * (center + up + down + left + right);
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                double center = B[i * n + j];
                double up     = B[(i - 1) * n + j];
                double down   = B[(i + 1) * n + j];
                double left   = B[i * n + (j - 1)];
                double right  = B[i * n + (j + 1)];
                A[i * n + j] = 0.2 * (center + up + down + left + right);
            }
        }
    }
}
