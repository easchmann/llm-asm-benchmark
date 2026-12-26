void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }
        for (long k = 0; k < nk; ++k) {
            double aik = A[i * nk + k];
            double alpha_aik = alpha * aik;
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] += alpha_aik * B[k * nj + j];
            }
        }
    }
}
