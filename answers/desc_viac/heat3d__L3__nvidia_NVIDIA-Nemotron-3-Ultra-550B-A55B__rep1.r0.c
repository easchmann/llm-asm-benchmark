void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, idx;
    long n2 = n * n;

    for (long step = 0; step < tsteps; ++step) {
        /* Update B from A */
        for (i = 1; i < n - 1; ++i) {
            for (j = 1; j < n - 1; ++j) {
                for (k = 1; k < n - 1; ++k) {
                    idx = (i * n + j) * n + k;
                    double sum = A[idx - n2] + A[idx + n2]
                               + A[idx - n]   + A[idx + n]
                               + A[idx - 1]   + A[idx + 1]
                               - 6.0 * A[idx];
                    B[idx] = A[idx] + 0.125 * sum;
                }
            }
        }

        /* Update A from B */
        for (i = 1; i < n - 1; ++i) {
            for (j = 1; j < n - 1; ++j) {
                for (k = 1; k < n - 1; ++k) {
                    idx = (i * n + j) * n + k;
                    double sum = B[idx - n2] + B[idx + n2]
                               + B[idx - n]   + B[idx + n]
                               + B[idx - 1]   + B[idx + 1]
                               - 6.0 * B[idx];
                    A[idx] = B[idx] + 0.125 * sum;
                }
            }
        }
    }
}
