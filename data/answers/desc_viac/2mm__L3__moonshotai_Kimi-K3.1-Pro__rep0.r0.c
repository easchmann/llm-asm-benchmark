void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta, double *tmp,
         const double *A, const double *B, const double *C, double *D)
{
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; ++i) {
        double *ti = t + i * nj;
        const double *ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ti[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = ai[k];
            const double *bk = b + k * nj;

            for (long j = 0; j < nj; ++j)
                ti[j] += aik * bk[j];
        }

        for (long j = 0; j < nj; ++j)
            ti[j] *= alpha;
    }

    /* D = beta * D + tmp * C */
    for (long i = 0; i < ni; ++i) {
        const double *ti = t + i * nj;
        double *di = d + i * nl;

        for (long j = 0; j < nl; ++j)
            di[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double tik = ti[k];
            const double *ck = c + k * nl;

            for (long j = 0; j < nl; ++j)
                di[j] += tik * ck[j];
        }
    }
}
