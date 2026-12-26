void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        for (long k = 0; k < m; k++) {
            double a_ik = A[i * m + k];
            if (alpha == 0.0 || a_ik == 0.0)
                continue;
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += alpha * a_ik * A[j * m + k];
            }
        }
    }
}
