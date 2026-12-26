void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        /* Scale the i-th row of C by beta */
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }

        /* Accumulate A[i][k] * B[k][j] into C[i][j] */
        for (long k = 0; k < nk; ++k) {
            double a_ik = alpha * A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] += a_ik * B[k * nj + j];
            }
        }
    }
}
