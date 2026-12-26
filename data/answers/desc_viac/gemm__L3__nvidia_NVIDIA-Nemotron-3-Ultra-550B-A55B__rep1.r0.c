void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Scale C by beta */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] = 0.0;
            }
        }
    } else if (beta != 1.0) {
        for (long i = 0; i < ni; ++i) {
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] *= beta;
            }
        }
    }

    /* Compute C += alpha * A * B with loop order i, k, j for cache efficiency */
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double aik = A[i * nk + k];
            double alpha_aik = alpha * aik;
            for (long j = 0; j < nj; ++j) {
                C[i * nj + j] += alpha_aik * B[k * nj + j];
            }
        }
    }
}
