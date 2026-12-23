void trmm(long m, long n, double alpha, const double *A, double *B) {
    if (alpha == 0.0) {
        for (long i = 0; i < m; ++i) {
            for (long k = 0; k < n; ++k) {
                B[i * n + k] = 0.0;
            }
        }
        return;
    }

    for (long i = 0; i < m; ++i) {
        /* Scale the i-th row of B by alpha */
        for (long k = 0; k < n; ++k) {
            B[i * n + k] *= alpha;
        }

        /* Add contributions from rows j > i (A is unit lower triangular) */
        for (long j = i + 1; j < m; ++j) {
            double alpha_aji = alpha * A[j * m + i];
            if (alpha_aji != 0.0) {
                for (long k = 0; k < n; ++k) {
                    B[i * n + k] += alpha_aji * B[j * n + k];
                }
            }
        }
    }
}
