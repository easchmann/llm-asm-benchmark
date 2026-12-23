void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long i = 0; i < m; ++i) {
        /* Scale the i-th row of B by alpha */
        for (long k = 0; k < n; ++k) {
            B[i * n + k] *= alpha;
        }
        /* Add contributions from rows below (j > i) */
        for (long j = i + 1; j < m; ++j) {
            double a = A[j * m + i] * alpha;   /* A[j][i] from the strictly lower part */
            for (long k = 0; k < n; ++k) {
                B[i * n + k] += a * B[j * n + k];
            }
        }
    }
}
