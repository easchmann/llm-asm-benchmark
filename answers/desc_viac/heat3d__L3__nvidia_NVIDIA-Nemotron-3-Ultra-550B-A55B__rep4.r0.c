void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k;
    long n2 = n * n;
    long stride_i = n2;
    long stride_j = n;
    long stride_k = 1;

    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (j = 1; j < n - 1; j++) {
                long base_ij = base_i + j * stride_j;
                for (k = 1; k < n - 1; k++) {
                    long idx = base_ij + k;
                    double center = A[idx];
                    double d2x = A[idx + stride_i] - 2.0 * center + A[idx - stride_i];
                    double d2y = A[idx + stride_j] - 2.0 * center + A[idx - stride_j];
                    double d2z = A[idx + stride_k] - 2.0 * center + A[idx - stride_k];
                    B[idx] = center + 0.125 * (d2x + d2y + d2z);
                }
            }
        }

        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            long base_i = i * stride_i;
            for (j = 1; j < n - 1; j++) {
                long base_ij = base_i + j * stride_j;
                for (k = 1; k < n - 1; k++) {
                    long idx = base_ij + k;
                    double center = B[idx];
                    double d2x = B[idx + stride_i] - 2.0 * center + B[idx - stride_i];
                    double d2y = B[idx + stride_j] - 2.0 * center + B[idx - stride_j];
                    double d2z = B[idx + stride_k] - 2.0 * center + B[idx - stride_k];
                    A[idx] = center + 0.125 * (d2x + d2y + d2z);
                }
            }
        }
    }
}
