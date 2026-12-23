/*
 * mm2:  tmp = alpha * A * B;   D = beta * D + tmp * C
 *
 * A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl,
 * tmp is ni x nj, all row-major.
 *
 * The loops use the i-k-j ordering so the innermost loop walks
 * contiguous memory.  For each individual output element, the
 * products are still accumulated in increasing k order, exactly
 * as in the straightforward i-j-k formulation.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    /* tmp = alpha * A * B */
    for (i = 0; i < ni; i++) {
        double *trow = tmp + i * nj;
        const double *arow = A + i * nk;

        for (j = 0; j < nj; j++)
            trow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            const double a = alpha * arow[k];
            const double *brow = B + k * nj;

            for (j = 0; j < nj; j++)
                trow[j] += a * brow[j];
        }
    }

    /* D = beta * D + tmp * C */
    for (i = 0; i < ni; i++) {
        double *drow = D + i * nl;
        const double *trow = tmp + i * nj;

        for (j = 0; j < nl; j++)
            drow[j] *= beta;

        for (k = 0; k < nj; k++) {
            const double t = trow[k];
            const double *crow = C + k * nl;

            for (j = 0; j < nl; j++)
                drow[j] += t * crow[j];
        }
    }
}
