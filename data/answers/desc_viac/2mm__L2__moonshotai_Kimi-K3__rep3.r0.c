/* mm2: D = alpha * A * B * C + beta * D
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj,
 * all row-major.
 *
 * Strategy:
 *   1. tmp = alpha * A * B   (ni x nj)
 *   2. D   = tmp * C + beta * D   (ni x nl)
 *
 * The inner loops walk rows contiguously for cache-friendly access.
 */

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; i++) {
        double *trow = tmp + i * nj;
        const double *Arow = A + i * nk;

        for (long j = 0; j < nj; j++)
            trow[j] = 0.0;

        for (long k = 0; k < nk; k++) {
            double a = alpha * Arow[k];
            const double *Brow = B + k * nj;
            for (long j = 0; j < nj; j++)
                trow[j] += a * Brow[j];
        }
    }

    /* D = tmp * C + beta * D */
    for (long i = 0; i < ni; i++) {
        double *Drow = D + i * nl;
        const double *trow = tmp + i * nj;

        for (long l = 0; l < nl; l++)
            Drow[l] *= beta;

        for (long j = 0; j < nj; j++) {
            double t = trow[j];
            const double *Crow = C + j * nl;
            for (long l = 0; l < nl; l++)
                Drow[l] += t * Crow[l];
        }
    }
}
