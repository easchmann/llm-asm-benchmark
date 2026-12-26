void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    for (long i = 0; i < ni; ++i) {
        double *t = tmp + i * nj;
        const double *a = A + i * nk;

        for (long j = 0; j < nj; ++j)
            t[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double alpha_aik = alpha * a[k];
            const double *b = B + k * nj;

            for (long j = 0; j < nj; ++j)
                t[j] += alpha_aik * b[j];
        }
    }

    for (long i = 0; i < ni; ++i) {
        const double *t = tmp + i * nj;
        double *d = D + i * nl;

        for (long j = 0; j < nl; ++j)
            d[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double tik = t[k];
            const double *c = C + k * nl;

            for (long j = 0; j < nl; ++j)
                d[j] += tik * c[j];
        }
    }
}
