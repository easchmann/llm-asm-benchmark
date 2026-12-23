void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /* Compute tmp = alpha * A * B. */
    for (long i = 0; i < ni; ++i) {
        const double *A_row = A + i * nk;
        double *tmp_row = tmp + i * nj;

        for (long j = 0; j < nj; ++j)
            tmp_row[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = A_row[k];
            const double *B_row = B + k * nj;

            for (long j = 0; j < nj; ++j)
                tmp_row[j] += aik * B_row[j];
        }

        for (long j = 0; j < nj; ++j)
            tmp_row[j] = alpha * tmp_row[j];
    }

    /* Compute D = beta * D + tmp * C. */
    for (long i = 0; i < ni; ++i) {
        const double *tmp_row = tmp + i * nj;
        double *D_row = D + i * nl;

        for (long j = 0; j < nl; ++j)
            D_row[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double tik = tmp_row[k];
            const double *C_row = C + k * nl;

            for (long j = 0; j < nl; ++j)
                D_row[j] += tik * C_row[j];
        }
    }
}
