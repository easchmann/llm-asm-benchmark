void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
        for (long k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k] * alpha;
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] += a_ik * B[k * nj + j];
            }
        }
    }
}
