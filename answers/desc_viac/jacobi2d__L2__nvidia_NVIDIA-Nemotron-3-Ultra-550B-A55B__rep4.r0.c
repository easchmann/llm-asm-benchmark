void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; ++step) {
        /* Update B from A */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long idx = i * n + j;
                double a_center = A[idx];
                double a_left   = A[idx - 1];
                double a_right  = A[idx + 1];
                double a_up     = A[(i - 1) * n + j];
                double a_down   = A[(i + 1) * n + j];
                B[idx] = 0.2 * (a_center + a_left + a_right + a_up + a_down);
            }
        }
        /* Update A from B */
        for (long i = 1; i < n - 1; ++i) {
            for (long j = 1; j < n - 1; ++j) {
                long idx = i * n + j;
                double b_center = B[idx];
                double b_left   = B[idx - 1];
                double b_right  = B[idx + 1];
                double b_up     = B[(i - 1) * n + j];
                double b_down   = B[(i + 1) * n + j];
                A[idx] = 0.2 * (b_center + b_left + b_right + b_up + b_down);
            }
        }
    }
}
