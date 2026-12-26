void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta, double *tmp,
         const double *A, const double *B, const double *C, double *D)
{
    for (long i = 0; i < ni; ++i) {
        double *tmp_row = tmp + i * nj;
        const double *a_row = A + i * nk;

        for (long j = 0; j < nj; ++j)
            tmp_row[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double a = alpha * a_row[k];
            const double *b_row = B + k * nj;

            for (long j = 0; j < nj; ++j)
                tmp_row[j] += a * b_row[j];
        }
    }

    for (long i = 0; i < ni; ++i) {
        double *d_row = D + i * nl;
        const double *tmp_row = tmp + i * nj;

        for (long j = 0; j < nl; ++j)
            d_row[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double t = tmp_row[k];
            const double *c_row = C + k * nl;

            for (long j = 0; j < nl; ++j)
                d_row[j] += t * c_row[j];
        }
    }
}
