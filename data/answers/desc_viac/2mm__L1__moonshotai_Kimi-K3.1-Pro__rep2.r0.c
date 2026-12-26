void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    for (long i = 0; i < ni; ++i) {
        double *tmp_row = tmp + i * nj;
        const double *A_row = A + i * nk;

        for (long j = 0; j < nj; ++j)
            tmp_row[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double a = A_row[k];
            const double *B_row = B + k * nj;

            for (long j = 0; j < nj; ++j)
                tmp_row[j] += a * B_row[j];
        }

        for (long j = 0; j < nj; ++j)
            tmp_row[j] *= alpha;
    }

    for (long i = 0; i < ni; ++i) {
        double *D_row = D + i * nl;
        const double *tmp_row = tmp + i * nj;

        for (long j = 0; j < nl; ++j)
            D_row[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double t = tmp_row[k];
            const double *C_row = C + k * nl;

            for (long j = 0; j < nl; ++j)
                D_row[j] += t * C_row[j];
        }
    }
}
