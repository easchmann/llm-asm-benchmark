#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k;

    /* tmp = alpha * A * B  (row-major, k-loop outer for B-row streaming) */
    for (i = 0; i < ni; i++) {
        double *trow = tmp + i * (size_t)nj;
        const double *arow = A + i * (size_t)nk;

        for (j = 0; j < nj; j++)
            trow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = alpha * arow[k];
            const double *brow = B + k * (size_t)nj;
            for (j = 0; j < nj; j++)
                trow[j] += a * brow[j];
        }
    }

    /* D = beta * D + tmp * C  (k-loop outer for C-row streaming) */
    for (i = 0; i < ni; i++) {
        double *drow = D + i * (size_t)nl;
        const double *trow = tmp + i * (size_t)nj;

        for (j = 0; j < nl; j++)
            drow[j] *= beta;

        for (k = 0; k < nj; k++) {
            double t = trow[k];
            const double *crow = C + k * (size_t)nl;
            for (j = 0; j < nl; j++)
                drow[j] += t * crow[j];
        }
    }
}
