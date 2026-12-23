void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B */
    for (i = 0; i < ni; ++i) {
        double *tmp_row = tmp + i * nj;
        const double *a_row = A + i * nk;

        for (j = 0; j < nj; ++j)
            tmp_row[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            const double aik = a_row[k];
            const double *b_row = B + k * nj;

            for (j = 0; j < nj; ++j)
                tmp_row[j] += aik * b_row[j];
        }

        for (j = 0; j < nj; ++j)
            tmp_row[j] *= alpha;
    }

    /* D = beta * D + tmp * C */
    for (i = 0; i < ni; ++i) {
        const double *tmp_row = tmp + i * nj;
        double *d_row = D + i * nl;

        for (l = 0; l < nl; ++l)
            d_row[l] *= beta;

        for (j = 0; j < nj; ++j) {
            const double tij = tmp_row[j];
            const double *c_row = C + j * nl;

            for (l = 0; l < nl; ++l)
                d_row[l] += tij * c_row[l];
        }
    }
}
