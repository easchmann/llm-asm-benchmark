void heat3d(long tsteps, long n, double *A, double *B) {
    long t, i, j, k;
    const double c = 0.125;

    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = A[idx];
                    double val = center
                        + c * (A[idx + n * n] - 2.0 * center + A[idx - n * n])
                        + c * (A[idx + n]     - 2.0 * center + A[idx - n])
                        + c * (A[idx + 1]     - 2.0 * center + A[idx - 1]);
                    B[idx] = val;
                }
            }
        }

        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = B[idx];
                    double val = center
                        + c * (B[idx + n * n] - 2.0 * center + B[idx - n * n])
                        + c * (B[idx + n]     - 2.0 * center + B[idx - n])
                        + c * (B[idx + 1]     - 2.0 * center + B[idx - 1]);
                    A[idx] = val;
                }
            }
        }
    }
}
