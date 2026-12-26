void heat3d(long tsteps, long n, double *A, double *B) {
    long stride_i = n * n;
    long stride_j = n;

    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (long j = 1; j < n - 1; j++) {
                long base_ij = base_i + j * stride_j;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base_ij + k;
                    double a = A[idx];
                    double di = A[idx + stride_i] - 2.0 * a + A[idx - stride_i];
                    double dj = A[idx + stride_j] - 2.0 * a + A[idx - stride_j];
                    double dk = A[idx + 1] - 2.0 * a + A[idx - 1];
                    B[idx] = a + 0.125 * (di + dj + dk);
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (long j = 1; j < n - 1; j++) {
                long base_ij = base_i + j * stride_j;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base_ij + k;
                    double b = B[idx];
                    double di = B[idx + stride_i] - 2.0 * b + B[idx - stride_i];
                    double dj = B[idx + stride_j] - 2.0 * b + B[idx - stride_j];
                    double dk = B[idx + 1] - 2.0 * b + B[idx - 1];
                    A[idx] = b + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
