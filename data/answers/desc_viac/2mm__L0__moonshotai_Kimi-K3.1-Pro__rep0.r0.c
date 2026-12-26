void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    double *restrict tbuf = tmp;
    double *restrict dbuf = D;
    const double *restrict amat = A;
    const double *restrict bmat = B;
    const double *restrict cmat = C;

    enum { ROW_BLOCK = 16, COL_BLOCK = 256 };

    for (long ii = 0; ii < ni; ) {
        const long ie = (ni - ii < ROW_BLOCK) ? ni : ii + ROW_BLOCK;

        /* Compute this block of tmp = alpha * A * B. */
        for (long jj = 0; jj < nj; ) {
            const long je = (nj - jj < COL_BLOCK) ? nj : jj + COL_BLOCK;

            for (long i = ii; i < ie; ++i) {
                double *trow = tbuf + i * nj;
                for (long j = jj; j < je; ++j)
                    trow[j] = 0.0;
            }

            for (long k = 0; k < nk; ++k) {
                const double *brow = bmat + k * nj;

                for (long i = ii; i < ie; ++i) {
                    const double a = alpha * amat[i * nk + k];
                    double *trow = tbuf + i * nj;

                    for (long j = jj; j < je; ++j)
                        trow[j] += a * brow[j];
                }
            }

            jj = je;
        }

        /* Update this block of D = beta * D + tmp * C. */
        for (long jj = 0; jj < nl; ) {
            const long je = (nl - jj < COL_BLOCK) ? nl : jj + COL_BLOCK;

            for (long i = ii; i < ie; ++i) {
                double *drow = dbuf + i * nl;
                for (long j = jj; j < je; ++j)
                    drow[j] *= beta;
            }

            for (long k = 0; k < nj; ++k) {
                const double *crow = cmat + k * nl;

                for (long i = ii; i < ie; ++i) {
                    const double t = tbuf[i * nj + k];
                    double *drow = dbuf + i * nl;

                    for (long j = jj; j < je; ++j)
                        drow[j] += t * crow[j];
                }
            }

            jj = je;
        }

        ii = ie;
    }
}
