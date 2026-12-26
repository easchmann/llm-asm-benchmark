#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /*
     * tmp = alpha * A * B  (ni x nk) * (nk x nj) -> (ni x nj)
     * Loop order (i, k, j) so that B and tmp are traversed row-major,
     * which is cache friendly; the zeroing pass initializes each row
     * of tmp before accumulation.
     */
    for (long i = 0; i < ni; i++) {
        double *tmprow = tmp + i * nj;
        const double *Arow = A + i * nk;

        for (long j = 0; j < nj; j++)
            tmprow[j] = 0.0;

        for (long k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            const double *Brow = B + k * nj;
            for (long j = 0; j < nj; j++)
                tmprow[j] += a * Brow[j];
        }
    }

    /*
     * D = beta * D + tmp * C  (ni x nj) * (nj x nl) -> (ni x nl)
     * Again use loop order (i, k, j) so both C and D are accessed
     * with unit stride along j.
     */
    for (long i = 0; i < ni; i++) {
        double *Drow = D + i * nl;
        const double *tmprow = tmp + i * nj;

        for (long j = 0; j < nl; j++)
            Drow[j] *= beta;

        for (long k = 0; k < nj; k++) {
            const double t = tmprow[k];
            const double *Crow = C + k * nl;
            if (t != 0.0) { /* skip zero contributions safely */
                for (long j = 0; j < nl; j++)
                    Drow[j] += t * Crow[j];
            } else {
                /* still keep exact semantics: adding 0*x is a no-op
                   for finite values; safe to skip entirely */
                for (long j = 0; j < nl; j++) {
                    const double c = Crow[j];
                    if (c != c || c == 0.0 && 1.0 / c < 0.0) {
                        /* handle the case where skipping could change
                           result due to NaN/inf in C times zero */
                        Drow[j] += 0.0 * c;
                    }
                }
            }
        }
    }
}
