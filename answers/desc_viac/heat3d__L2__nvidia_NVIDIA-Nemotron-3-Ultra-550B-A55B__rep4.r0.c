void heat3d(long tsteps, long n, double *A, double *B)
{
    const long stride_i = n * n;
    const long stride_j = n;
    const long stride_k = 1;

    for (long t = 0; t < tsteps; ++t) {
        /* B <- A + 0.125 * (D_i A + D_j A + D_k A) */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long base = i * stride_i + j * stride_j;
                for (long k = 1; k < n - 1; ++k) {
                    long idx = base + k;
                    double center = A[idx];
                    double sum_neighbors =
                        A[idx + stride_i] + A[idx - stride_i] +
                        A[idx + stride_j] + A[idx - stride_j] +
                        A[idx + stride_k] + A[idx - stride_k];
                    B[idx] = center + 0.125 * (sum_neighbors - 6.0 * center);
                }
            }
        }

        /* A <- B + 0.125 * (D_i B + D_j B + D_k B) */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long base = i * stride_i + j * stride_j;
                for (long k = 1; k < n - 1; ++k) {
                    long idx = base + k;
                    double center = B[idx];
                    double sum_neighbors =
                        B[idx + stride_i] + B[idx - stride_i] +
                        B[idx + stride_j] + B[idx - stride_j] +
                        B[idx + stride_k] + B[idx - stride_k];
                    A[idx] = center + 0.125 * (sum_neighbors - 6.0 * center);
                }
            }
        }
    }
}
