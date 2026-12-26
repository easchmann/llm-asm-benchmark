void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* Arrays are guaranteed not to overlap; restrict-qualified locals
       let the compiler optimize the inner loop. */
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    for (long i = 0; i < ni; i++) {
        double *ci = c + i * nj;

        for (long j = 0; j < nj; j++)
            ci[j] *= beta;

        for (long k = 0; k < nk; k++) {
            double aik = alpha * a[i * nk + k];
            const double *bk = b + k * nj;

            for (long j = 0; j < nj; j++)
                ci[j] += aik * bk[j];
        }
    }
}
