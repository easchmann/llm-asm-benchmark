#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k;

    /* tmp = alpha * A * B  (A: ni x nk, B: nk x nj, tmp: ni x nj) */
    for (i = 0; i < ni; i++) {
        double *trow = tmp + i * nj;
        const double *arow = A + i * nk;

        for (j = 0; j < nj; j++)
            trow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            const double a = arow[k];
            const double *brow = B + k * nj;
            for (j = 0; j < nj; j++)
                trow[j] += a * brow[j];
        }

        if (alpha != 1.0) {
            for (j = 0; j < nj; j++)
                trow[j] *= alpha;
        }
    }

    /* D = beta * D + tmp * C  (tmp: ni x nj, C: nj x nl, D: ni x nl) */
    for (i = 0; i < ni; i++) {
        const double *trow = tmp + i * nj;
        double *drow = D + i * nl;

        for (j = 0; j < nl; j++)
            drow[j] *= beta;

        for (k = 0; k < nj; k++) {
            const double t = trow[k];
            if (t == 0.0)
                continue;
            const double *crow = C + k * nl;
            for (j = 0; j < nl; j++)
                drow[j] += t * crow[j];
        }
    }
}
