void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the lower triangle of row i by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Update with alpha * A * A^T
        for (long k = 0; k < m; k++) {
            double a_ik = A[i * m + k];
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += alpha * a_ik * A[j * m + k];
            }
        }
    }
}
