void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Scale C by beta */
    for (i = 0; i < ni; i++) {
        long c_offset = i * nj;
        for (j = 0; j < nj; j++) {
            C[c_offset + j] *= beta;
        }
    }

    /* C += alpha * A * B */
    for (i = 0; i < ni; i++) {
        long a_offset = i * nk;
        long c_offset = i * nj;
        for (k = 0; k < nk; k++) {
            double aik = alpha * A[a_offset + k];
            long b_offset = k * nj;
            for (j = 0; j < nj; j++) {
                C[c_offset + j] += aik * B[b_offset + j];
            }
        }
    }
}
