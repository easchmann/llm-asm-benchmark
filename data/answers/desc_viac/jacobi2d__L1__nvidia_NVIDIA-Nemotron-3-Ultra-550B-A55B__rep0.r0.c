void jacobi2d(long tsteps, long n, double *A, double *B) {
    const double factor = 0.2;
    for (long step = 0; step < tsteps; ++step) {
        // Update B from A
        for (long i = 1; i < n - 1; ++i) {
            long i_n = i * n;
            long i_n_n = (i + 1) * n;
            long i_n_p = (i - 1) * n;
            for (long j = 1; j < n - 1; ++j) {
                B[i_n + j] = factor * (A[i_n + j] + A[i_n + j - 1] + A[i_n + j + 1] +
                                       A[i_n_n + j] + A[i_n_p + j]);
            }
        }
        // Update A from B
        for (long i = 1; i < n - 1; ++i) {
            long i_n = i * n;
            long i_n_n = (i + 1) * n;
            long i_n_p = (i - 1) * n;
            for (long j = 1; j < n - 1; ++j) {
                A[i_n + j] = factor * (B[i_n + j] + B[i_n + j - 1] + B[i_n + j + 1] +
                                       B[i_n_n + j] + B[i_n_p + j]);
            }
        }
    }
}
