void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; ++i) {
        double *Ci = C + i * nj;

        for (long j = 0; j < nj; ++j) {
            Ci[j] = beta * Ci[j];
        }

        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * A[i * nk + k];
            const double *Bk = B + k * nj;

            for (long j = 0; j < nj; ++j) {
                Ci[j] = Ci[j] + aik * Bk[j];
            }
        }
    }
}
