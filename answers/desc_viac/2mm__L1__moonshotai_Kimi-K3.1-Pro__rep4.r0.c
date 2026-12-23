void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    double *restrict tmp_base = tmp;
    const double *restrict a_base = A;
    const double *restrict b_base = B;
    const double *restrict c_base = C;
    double *restrict d_base = D;

    for (long i = 0; i < ni; ++i) {
        double *trow = tmp_base + i * nj;
        const double *arow = a_base + i * nk;

        for (long j = 0; j < nj; ++j)
            trow[j] = 0.0;

        /* Form one row of tmp = alpha * A * B. */
        for (long k = 0; k < nk; ++k) {
            const double a = alpha * arow[k];
            const double *brow = b_base + k * nj;

            for (long j = 0; j < nj; ++j)
                trow[j] += a * brow[j];
        }

        double *drow = d_base + i * nl;

        for (long j = 0; j < nl; ++j)
            drow[j] = beta * drow[j];

        /* Use the completed tmp row to update the corresponding D row. */
        for (long k = 0; k < nj; ++k) {
            const double t = trow[k];
            const double *crow = c_base + k * nl;

            for (long j = 0; j < nl; ++j)
                drow[j] += t * crow[j];
        }
    }
}
