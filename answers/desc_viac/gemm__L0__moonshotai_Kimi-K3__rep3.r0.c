void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    for (long i = 0; i < ni; i++) {
        double *restrict c = C + (size_t)i * (size_t)nj;
        const double *restrict a = A + (size_t)i * (size_t)nk;

        for (long j = 0; j < nj; j++)
            c[j] *= beta;

        for (long k = 0; k < nk; k++) {
            const double *restrict b = B + (size_t)k * (size_t)nj;
            const double aik = alpha * a[k];
            for (long j = 0; j < nj; j++)
                c[j] += aik * b[j];
        }
    }
}
