void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long i = 0; i < m; ++i) {
        for (long j = 0; j < n; ++j) {
            double sum = B[i * n + j];  // diagonal contribution (A^T[i][i] = 1)
            for (long k = i + 1; k < m; ++k) {
                // A^T[i][k] = A[k][i] for k > i (strictly lower part of A)
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
