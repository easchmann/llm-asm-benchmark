void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    for (long i = 0; i < ni; ++i) {
        double *trow = tmp + i * nj;
        const double *arow = A + i * nk;

        /* Form one row of tmp = alpha * A * B. */
        for (long j = 0; j < nj; ++j)
            trow[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double a = alpha * arow[k];
            const double *brow = B + k * nj;

            for (long j = 0; j < nj; ++j)
                trow[j] += a * brow[j];
        }

        /* Form D = tmp * C + beta * D, one row at a time. */
        double *drow = D + i * nl;

        for (long j = 0; j < nl; ++j)
            drow[j] *= beta;

        for (long k = 0; k < nj; ++k) {
            const double t = trow[k];
            const double *crow = C + k * nl;

            for (long j = 0; j < nl; ++j)
                drow[j] += t * crow[j];
        }
    }
}
