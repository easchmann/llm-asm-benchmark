void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Scale C by beta */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }

    /* Cache-blocking parameters */
    const long BLOCK_I = 64;
    const long BLOCK_J = 64;
    const long BLOCK_K = 64;

    /* Blocked matrix multiplication: C += alpha * A * B */
    for (long ii = 0; ii < ni; ii += BLOCK_I) {
        long i_end = (ii + BLOCK_I < ni) ? ii + BLOCK_I : ni;
        for (long kk = 0; kk < nk; kk += BLOCK_K) {
            long k_end = (kk + BLOCK_K < nk) ? kk + BLOCK_K : nk;
            for (long jj = 0; jj < nj; jj += BLOCK_J) {
                long j_end = (jj + BLOCK_J < nj) ? jj + BLOCK_J : nj;

                for (long i = ii; i < i_end; i++) {
                    for (long k = kk; k < k_end; k++) {
                        double a_ik = A[i * nk + k];
                        for (long j = jj; j < j_end; j++) {
                            C[i * nj + j] += alpha * a_ik * B[k * nj + j];
                        }
                    }
                }
            }
        }
    }
}
