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
        double *trow = t + i * nj;
        const double *arow = a + i * nk;

        for (long j = 0; j < nj; ++j)
            trow[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aa = alpha * arow[k];
            const double *brow = b + k * nj;

            for (long j = 0; j < nj; ++j)
                trow[j] += aa * brow[j];
        }
    }

    /* D = tmp * C + beta * D */
    for (long i = 0; i < ni; ++i) {
        double *drow = d + i * nl;
        const double *trow = t + i * nj;

        for (long l = 0; l < nl; ++l)
            drow[l] *= beta;

        for (long j = 0; j < nj; ++j) {
            const double tv = trow[j];
            const double *crow = c + j * nl;

            for (long l = 0; l < nl; ++l)
                drow[l] += tv * crow[l];
        }
    }
}
