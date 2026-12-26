void heat3d(long tsteps, long n, double *A, double *B) {
    long stride_i = n * n;
    long stride_j = n;
    long stride_k = 1;

    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (long j = 1; j < n - 1; j++) {
                long base = base_i + j * stride_j;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double sum = A[idx - stride_i] + A[idx + stride_i]
                               + A[idx - stride_j] + A[idx + stride_j]
                               + A[idx - stride_k] + A[idx + stride_k];
                    B[idx] = 0.25 * A[idx] + 0.125 * sum;
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (long j = 1; j < n - 1; j++) {
                long base = base_i + j * stride_j;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double sum = B[idx - stride_i] + B[idx + stride_i]
                               + B[idx - stride_j] + B[idx + stride_j]
                               + B[idx - stride_k] + B[idx + stride_k];
                    A[idx] = 0.25 * B[idx] + 0.125 * sum;
                }
            }
        }
    }
}
