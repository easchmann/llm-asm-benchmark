void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k;

    /* tmp = alpha * A * B
       A is ni x nk, B is nk x nj, tmp is ni x nj, all row-major. */
    for (i = 0; i < ni; i++) {
        double *tmp_row = tmp + i * nj;
        const double *A_row = A + i * nk;

        for (j = 0; j < nj; j++)
            tmp_row[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = alpha * A_row[k];
            const double *B_row = B + k * nj;
            for (j = 0; j < nj; j++)
                tmp_row[j] += a * B_row[j];
        }
    }

    /* D = beta * D + tmp * C
       tmp is ni x nj, C is nj x nl, D is ni x nl, all row-major. */
    for (i = 0; i < ni; i++) {
        double *D_row = D + i * nl;
        const double *tmp_row = tmp + i * nj;

        for (j = 0; j < nl; j++)
            D_row[j] *= beta;

        for (k = 0; k < nj; k++) {
            double t = tmp_row[k];
            const double *C_row = C + k * nl;
            for (j = 0; j < nl; j++)
                D_row[j] += t * C_row[j];
        }
    }
}
