void jacobi2d(long tsteps, long n, double *A, double *B) {
    const double factor = 0.2;
    long i, j, step;
    for (step = 0; step < tsteps; ++step) {
        /* Update B from A */
        for (i = 1; i < n - 1; ++i) {
            long i_n = i * n;
            long i_n_minus = (i - 1) * n;
            long i_n_plus = (i + 1) * n;
            for (j = 1; j < n - 1; ++j) {
                B[i_n + j] = factor * (A[i_n + j] + A[i_n + j - 1] + A[i_n + j + 1] +
                                       A[i_n_plus + j] + A[i_n_minus + j]);
            }
        }
        /* Update A from B */
        for (i = 1; i < n - 1; ++i) {
            long i_n = i * n;
            long i_n_minus = (i - 1) * n;
            long i_n_plus = (i + 1) * n;
            for (j = 1; j < n - 1; ++j) {
                A[i_n + j] = factor * (B[i_n + j] + B[i_n + j - 1] + B[i_n + j + 1] +
                                       B[i_n_plus + j] + B[i_n_minus + j]);
            }
        }
    }
}
