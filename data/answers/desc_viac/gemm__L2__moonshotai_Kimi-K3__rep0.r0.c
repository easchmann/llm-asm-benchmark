void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *Ci = C + i * nj;

        /* C_i = beta * C_i */
        for (long j = 0; j < nj; j++)
            Ci[j] *= beta;

        /* C_i += alpha * A[i][k] * B[k][:] */
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            const double *Bk = B + k * nj;
            for (long j = 0; j < nj; j++)
                Ci[j] += a * Bk[j];
        }
    }
}
