#include <math.h>

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    /* tmp = alpha * A * B  (ni x nk) * (nk x nj) = ni x nj */
    for (long i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *Trow = tmp + i * nj;
        /* initialize tmp row to zero */
        for (long j = 0; j < nj; j++) {
            Trow[j] = 0.0;
        }
        for (long k = 0; k < nk; k++) {
            const double a = Arow[k];
            if (a != 0.0) {
                const double *Brow = B + k * nj;
                for (long j = 0; j < nj; j++) {
                    Trow[j] += a * Brow[j];
                }
            }
        }
        /* scale by alpha */
        for (long j = 0; j < nj; j++) {
            Trow[j] *= alpha;
        }
    }

    /* D = beta * D + tmp * C  (ni x nj) * (nj x nl) = ni x nl */
    for (long i = 0; i < ni; i++) {
        const double *Trow = tmp + i * nj;
        double *Drow = D + i * nl;
        /* scale existing D row by beta */
        for (long j = 0; j < nl; j++) {
            Drow[j] *= beta;
        }
        for (long k = 0; k < nj; k++) {
            const double t = Trow[k];
            if (t != 0.0) {
                const double *Crow = C + k * nl;
                for (long j = 0; j < nl; j++) {
                    Drow[j] += t * Crow[j];
                }
            }
        }
    }
}
