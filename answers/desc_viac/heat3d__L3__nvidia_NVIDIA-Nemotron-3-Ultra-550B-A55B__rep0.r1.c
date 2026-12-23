void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    const double factor = 0.125;

    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long i_n2_prev = (i - 1) * n2;
            long i_n2_next = (i + 1) * n2;
            for (j = 1; j < n - 1; j++) {
                long j_n = j * n;
                long j_n_prev = (j - 1) * n;
                long j_n_next = (j + 1) * n;
                long ij_n = i_n2 + j_n;
                long ij_n_prev = i_n2 + j_n_prev;
                long ij_n_next = i_n2 + j_n_next;
                long ij_n_prev_i = i_n2_prev + j_n;
                long ij_n_next_i = i_n2_next + j_n;
                for (k = 1; k < n - 1; k++) {
                    long idx = ij_n + k;
                    double a = A[idx];
                    double sum_neighbors =
                        A[ij_n_prev_i + k] + A[ij_n_next_i + k] +
                        A[ij_n_prev + k] + A[ij_n_next + k] +
                        A[idx - 1] + A[idx + 1];
                    B[idx] = a + factor * (sum_neighbors - 6.0 * a);
                }
            }
        }

        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long i_n2_prev = (i - 1) * n2;
            long i_n2_next = (i + 1) * n2;
            for (j = 1; j < n - 1; j++) {
                long j_n = j * n;
                long j_n_prev = (j - 1) * n;
                long j_n_next = (j + 1) * n;
                long ij_n = i_n2 + j_n;
                long ij_n_prev = i_n2 + j_n_prev;
                long ij_n_next = i_n2 + j_n_next;
                long ij_n_prev_i = i_n2_prev + j_n;
                long ij_n_next_i = i_n2_next + j_n;
                for (k = 1; k < n - 1; k++) {
                    long idx = ij_n + k;
                    double b = B[idx];
                    double sum_neighbors =
                        B[ij_n_prev_i + k] + B[ij_n_next_i + k] +
                        B[ij_n_prev + k] + B[ij_n_next + k] +
                        B[idx - 1] + B[idx + 1];
                    A[idx] = b + factor * (sum_neighbors - 6.0 * b);
                }
            }
        }
    }
}
