void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    const double neighbor_weight = 0.125;
    const double center_weight = 0.25;

    for (t = 0; t < tsteps; t++) {
        // Step 1: compute B from A
        for (i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_plus_n = (i + 1) * n;
            long i_minus_n = (i - 1) * n;
            for (j = 1; j < n - 1; j++) {
                long idx = (i_n + j) * n;
                long idx_i_plus = (i_plus_n + j) * n;
                long idx_i_minus = (i_minus_n + j) * n;
                long idx_j_plus = (i_n + j + 1) * n;
                long idx_j_minus = (i_n + j - 1) * n;
                for (k = 1; k < n - 1; k++) {
                    long off = idx + k;
                    double a_ijk = A[off];
                    B[off] = neighbor_weight * (A[idx_i_plus + k] + A[idx_i_minus + k] +
                                                A[idx_j_plus + k] + A[idx_j_minus + k] +
                                                A[off + 1] + A[off - 1]) +
                              center_weight * a_ijk;
                }
            }
        }
        // Step 2: compute A from B
        for (i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_plus_n = (i + 1) * n;
            long i_minus_n = (i - 1) * n;
            for (j = 1; j < n - 1; j++) {
                long idx = (i_n + j) * n;
                long idx_i_plus = (i_plus_n + j) * n;
                long idx_i_minus = (i_minus_n + j) * n;
                long idx_j_plus = (i_n + j + 1) * n;
                long idx_j_minus = (i_n + j - 1) * n;
                for (k = 1; k < n - 1; k++) {
                    long off = idx + k;
                    double b_ijk = B[off];
                    A[off] = neighbor_weight * (B[idx_i_plus + k] + B[idx_i_minus + k] +
                                                B[idx_j_plus + k] + B[idx_j_minus + k] +
                                                B[off + 1] + B[off - 1]) +
                              center_weight * b_ijk;
                }
            }
        }
    }
}
