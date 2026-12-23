void jacobi2d(long tsteps, long n, double *A, double *B) {
    long t, i, j;
    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double a_center = A[i * n + j];
                double a_left   = A[i * n + (j - 1)];
                double a_right  = A[i * n + (j + 1)];
                double a_up     = A[(i - 1) * n + j];
                double a_down   = A[(i + 1) * n + j];
                B[i * n + j] = 0.2 * (a_center + a_left + a_right + a_up + a_down);
            }
        }
        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                double b_center = B[i * n + j];
                double b_left   = B[i * n + (j - 1)];
                double b_right  = B[i * n + (j + 1)];
                double b_up     = B[(i - 1) * n + j];
                double b_down   = B[(i + 1) * n + j];
                A[i * n + j] = 0.2 * (b_center + b_left + b_right + b_up + b_down);
            }
        }
    }
}
