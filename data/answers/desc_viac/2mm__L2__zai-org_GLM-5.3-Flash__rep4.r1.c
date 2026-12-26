#include <math.h>

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B   (ni x nj) */
    if (alpha == 0.0) {
        for (i = 0; i < ni; i++) {
            double *trow = tmp + (long)i * (long)nj;
            for (j = 0; j < nj; j++)
                trow[j] = 0.0;
        }
    } else {
        for (i = 0; i < ni; i++) {
            double *trow = tmp + (long)i * (long)nj;
            const double *arow = A + (long)i * (long)nk;
            for (j = 0; j < nj; j++)
                trow[j] = 0.0;
            for (k = 0; k < nk; k++) {
                double a = alpha * arow[k];
                if (a == 0.0)
                    continue;
                const double *brow = B + (long)k * (long)nj;
                for (j = 0; j < nj; j++)
                    trow[j] += a * brow[j];
            }
        }
    }

    /* D = beta * D + tmp * C   (ni x nl) */
    for (i = 0; i < ni; i++) {
        double *drow = D + (long)i * (long)nl;
        const double *trow = tmp + (long)i * (long)nj;

        if (beta == 0.0) {
            for (l = 0; l < nl; l++)
                drow[l] = 0.0;
        } else if (beta != 1.0) {
            for (l = 0; l < nl; l++)
                drow[l] *= beta;
        }

        for (j = 0; j < nj; j++) {
            double t = trow[j];
            if (t == 0.0)
                continue;
            const double *crow = C + (long)j * (long)nl;
            for (l = 0; l < nl; l++)
                drow[l] += t * crow[l];
        }
    }
}
