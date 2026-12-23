void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* tmp = alpha * A * B, using the i-k-j loop order so the inner
       loop walks both tmp and B rows contiguously. */
    for (long i = 0; i < ni; i++) {
        double *restrict ti = t + i * nj;
        const double *restrict ai = a + i * nk;
        for (long j = 0; j < nj; j++)
            ti[j] = 0.0;
        for (long k = 0; k < nk; k++) {
            const double aik = alpha * ai[k];
            const double *restrict bk = b + k * nj;
            for (long j = 0; j < nj; j++)
                ti[j] += aik * bk[j];
        }
    }

    /* D = beta * D + tmp * C */
    for (long i = 0; i < ni; i++) {
        double *restrict di = d + i * nl;
        const double *restrict ti = t + i * nj;
        for (long j = 0; j < nl; j++)
            di[j] *= beta;
        for (long k = 0; k < nj; k++) {
            const double tik = ti[k];
            const double *restrict ck = c + k * nl;
            for (long j = 0; j < nl; j++)
                di[j] += tik * ck[j];
        }
    }
}
