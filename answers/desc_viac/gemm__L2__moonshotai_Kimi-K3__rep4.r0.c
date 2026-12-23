void gemm(long ni, long nj, long nk,
          double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; ++i) {
        double *Ci = C + i * nj;
        const double *Ai = A + i * nk;

        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;

            for (long k = 0; k < nk; ++k) {
                sum += Ai[k] * B[k * nj + j];
            }

            Ci[j] = alpha * sum + beta * Ci[j];
        }
    }
}
