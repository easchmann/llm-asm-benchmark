void jacobi2d(long tsteps, long n, double *A, double *B) {
    long i, j, step;
    const double factor = 0.2;
    for (step = 0; step < tsteps; step++) {
        /* Compute B from A */
        for (i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_n_minus = (i - 1) * n;
            long i_n_plus = (i + 1) * n;
            for (j = 1; j < n - 1; j++) {
                double sum = A[i_n + j] + A[i_n + j - 1] + A[i_n + j + 1]
                           + A[i_n_minus + j] + A[i_n_plus + j];
                B[i_n + j] = factor * sum;
            }
        }
        /* Compute A from B */
        for (i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_n_minus = (i - 1) * n;
            long i_n_plus = (i + 1) * n;
            for (j = 1; j < n - 1; j++) {
                double sum = B[i_n + j] + B[i_n + j - 1] + B[i_n + j + 1]
                           + B[i_n_minus + j] + B[i_n_plus + j];
                A[i_n + j] = factor * sum;
            }
        }
    }
}
