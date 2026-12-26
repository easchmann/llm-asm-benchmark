void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] = beta * C[i * nj + j];
        }
        for (long k = 0; k < nk; k++) {
            double aik = alpha * A[i * nk + k];
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] = C[i * nj + j] + aik * B[k * nj + j];
            }
        }
    }
}
