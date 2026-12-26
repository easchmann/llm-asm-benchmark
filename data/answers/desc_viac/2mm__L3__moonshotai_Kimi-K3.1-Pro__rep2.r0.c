void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    double *restrict t = tmp;
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict d = D;

    /* Form tmp = alpha * A * B using row-major, unit-stride inner loops. */
    for (long i = 0; i < ni; ++i) {
        const double *ai = a + i * nk;
        double *ti = t + i * nj;

        for (long j = 0; j < nj; ++j)
            ti[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = alpha * ai[k];
            const double *bk = b + k * nj;

            for (long j = 0; j < nj; ++j)
                ti[j] += aik * bk[j];
        }
    }

    /* Form D = beta * D + tmp * C. */
    for (long i = 0; i < ni; ++i) {
        const double *ti = t + i * nj;
        double *di = d + i * nl;

        for (long l = 0; l < nl; ++l)
            di[l] *= beta;

        for (long j = 0; j < nj; ++j) {
            const double tij = ti[j];
            const double *cj = c + j * nl;

            for (long l = 0; l < nl; ++l)
                di[l] += tij * cj[l];
        }
    }
}
