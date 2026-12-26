void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // Scale C by beta
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }
    }

    // C += alpha * A * B
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double a_ik = A[i * nk + k];
            double alpha_a = alpha * a_ik;
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] += alpha_a * B[k * nj + j];
            }
        }
    }
}
