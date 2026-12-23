void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta */
    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }
    }

    /* Compute alpha * A * B and accumulate into C */
    for (i = 0; i < ni; ++i) {
        for (k = 0; k < nk; ++k) {
            double a = A[i * nk + k];
            for (j = 0; j < nj; ++j) {
                C[i * nj + j] += alpha * a * B[k * nj + j];
            }
        }
    }
}
