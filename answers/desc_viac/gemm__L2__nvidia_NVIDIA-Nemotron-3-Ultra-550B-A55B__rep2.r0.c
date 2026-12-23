void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Scale C by beta */
    if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            long i_nj = i * nj;
            for (long j = 0; j < nj; ++j) {
                C[i_nj + j] *= beta;
            }
        }
    }

    /* Compute C += alpha * A * B using i-k-j loop order for cache efficiency */
    if (alpha != 0.0) {
        for (long i = 0; i < ni; ++i) {
            long i_nk = i * nk;
            long i_nj = i * nj;
            for (long k = 0; k < nk; ++k) {
                double aik = A[i_nk + k];
                if (aik != 0.0) {
                    double alpha_aik = alpha * aik;
                    long k_nj = k * nj;
                    for (long j = 0; j < nj; ++j) {
                        C[i_nj + j] += alpha_aik * B[k_nj + j];
                    }
                }
            }
        }
    }
}
