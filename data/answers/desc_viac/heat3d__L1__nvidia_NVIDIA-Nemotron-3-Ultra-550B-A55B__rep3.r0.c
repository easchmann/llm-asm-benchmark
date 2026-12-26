void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double center = A[idx];
                    double val = center;
                    val += 0.125 * (A[idx + n2] - 2.0 * center + A[idx - n2]);
                    val += 0.125 * (A[idx + n] - 2.0 * center + A[idx - n]);
                    val += 0.125 * (A[idx + 1] - 2.0 * center + A[idx - 1]);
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
                    double val = center;
                    val += 0.125 * (B[idx + n2] - 2.0 * center + B[idx - n2]);
                    val += 0.125 * (B[idx + n] - 2.0 * center + B[idx - n]);
                    val += 0.125 * (B[idx + 1] - 2.0 * center + B[idx - 1]);
                    A[idx] = val;
                }
            }
        }
    }
}
