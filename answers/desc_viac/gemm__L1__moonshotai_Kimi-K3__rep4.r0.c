void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *restrict Ci = C + i * nj;
        const double *restrict Ai = A + i * nk;

        /* C[i][j] <- beta * C[i][j] */
        for (long j = 0; j < nj; j++)
            Ci[j] *= beta;

        /* C[i][j] <- C[i][j] + alpha * A[i][k] * B[k][j] */
        for (long k = 0; k < nk; k++) {
            const double aik = alpha * Ai[k];
            const double *restrict Bk = B + k * nj;
            for (long j = 0; j < nj; j++)
                Ci[j] += aik * Bk[j];
        }
    }
}
