#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;

    /* tmp = alpha * (A * B), where A is ni x nk and B is nk x nj.
       Loop order i -> k -> j gives unit-stride access to both A and B
       in the inner loop for row-major matrices. */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + (size_t)i * (size_t)nk;
        double *Trow = tmp + (size_t)i * (size_t)nj;

        /* initialize tmp row to zero */
        for (j = 0; j < nj; j++)
            Trow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = Arow[k];
            if (a != 0.0) {
                const double *Brow = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Trow[j] += a * Brow[j];
            }
        }

        /* apply alpha */
        for (j = 0; j < nj; j++)
            Trow[j] *= alpha;
    }

    /* D = beta * D + tmp * C, where tmp is ni x nj and C is nj x nl.
       Loop order i -> j -> l gives unit-stride access to C's rows. */
    for (i = 0; i < ni; i++) {
        const double *Trow = tmp + (size_t)i * (size_t)nj;
        double *Drow = D + (size_t)i * (size_t)nl;

        if (beta == 0.0) {
            for (l = 0; l < nl; l++)
                Drow[l] = 0.0;
        } else {
            for (l = 0; l < nl; l++)
                Drow[l] *= beta;
        }

        for (j = 0; j < nj; j++) {
            double t = Trow[j];
            if (t != 0.0) {
                const double *Crow = C + (size_t)j * (size_t)nl;
                for (l = 0; l < nl; l++)
                    Drow[l] += t * Crow[l];
            }
        }
    }
}
