void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    for (long i = 0; i < ni; ++i) {
        double *const ci = c + i * nj;
        const double *const ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ci[j] *= beta;

        for (long k = 0; k < nk; ++k) {
            const double alpha_aik = alpha * ai[k];
            const double *const bk = b + k * nj;

            for (long j = 0; j < nj; ++j)
                ci[j] += alpha_aik * bk[j];
        }
    }
}
