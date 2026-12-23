void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *restrict c = C + i * nj;
        const double *restrict a = A + i * nk;

        for (long j = 0; j < nj; j++)
            c[j] *= beta;

        for (long k = 0; k < nk; k++) {
            const double t = alpha * a[k];
            const double *restrict b = B + k * nj;
            for (long j = 0; j < nj; j++)
                c[j] += t * b[j];
        }
    }
}
