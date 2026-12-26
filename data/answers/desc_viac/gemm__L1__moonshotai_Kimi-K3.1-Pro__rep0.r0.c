void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; ++i) {
        double *c = C + i * nj;
        const double *a = A + i * nk;

        for (long j = 0; j < nj; ++j) {
            c[j] = beta * c[j];
        }

        for (long k = 0; k < nk; ++k) {
            const double alpha_aik = alpha * a[k];
            const double *b = B + k * nj;

            for (long j = 0; j < nj; ++j) {
                c[j] = c[j] + alpha_aik * b[j];
            }
        }
    }
}
