void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* First, scale C by beta */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }

    /* Then compute C += alpha * A * B */
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k];
            double alpha_a = alpha * a_ik;
            for (j = 0; j < nj; j++) {
                C[i * nj + j] += alpha_a * B[k * nj + j];
            }
        }
    }
}
