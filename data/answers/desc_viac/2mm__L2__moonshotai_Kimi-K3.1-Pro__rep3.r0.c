void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; ++i) {
        double *const ti = t + i * nj;
        const double *const ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ti[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double alpha_aik = alpha * ai[k];
            const double *const bk = b + k * nj;

            for (long j = 0; j < nj; ++j)
                ti[j] += alpha_aik * bk[j];
        }
    }

    /* D = tmp * C + beta * D */
    for (long i = 0; i < ni; ++i) {
        const double *const ti = t + i * nj;
        double *const di = d + i * nl;

        for (long j = 0; j < nl; ++j)
            di[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double tik = ti[k];
            const double *const ck = c + k * nl;

            for (long j = 0; j < nl; ++j)
                di[j] += tik * ck[j];
        }
    }
}
