void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    /* The caller guarantees the arrays do not overlap. */
    double *restrict Cr = C;
    const double *restrict Ar = A;
    const double *restrict Br = B;

    for (long i = 0; i < ni; i++) {
        double *restrict Ci = Cr + i * nj;
        const double *restrict Ai = Ar + i * nk;

        for (long j = 0; j < nj; j++)
            Ci[j] *= beta;

        for (long k = 0; k < nk; k++) {
            const double a = alpha * Ai[k];
            const double *restrict Bk = Br + k * nj;
            for (long j = 0; j < nj; j++)
                Ci[j] += a * Bk[j];
        }
    }
}
