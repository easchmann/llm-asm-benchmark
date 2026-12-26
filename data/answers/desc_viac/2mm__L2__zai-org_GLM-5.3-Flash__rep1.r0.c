#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B  (ni x nj) */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *tmprow = tmp + i * nj;

        /* initialize row with alpha * A[i,:] scaled B first column entries */
        for (j = 0; j < nj; j++)
            tmprow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = Arow[k];
            if (a == 0.0)
                continue;
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                tmprow[j] += a * Brow[j];
        }

        if (alpha != 1.0) {
            for (j = 0; j < nj; j++)
                tmprow[j] *= alpha;
        }
    }

    /* D = beta * D + tmp * C  (tmp is ni x nj, C is nj x nl) */
    for (i = 0; i < ni; i++) {
        const double *tmprow = tmp + i * nj;
        double *Drow = D + i * nl;

        if (beta == 0.0) {
            for (l = 0; l < nl; l++)
                Drow[l] = 0.0;
        } else if (beta != 1.0) {
            for (l = 0; l < nl; l++)
                Drow[l] *= beta;
        }

        for (j = 0; j < nj; j++) {
            double t = tmprow[j];
            if (t == 0.0)
                continue;
            const double *Crow = C + j * nl;
            for (l = 0; l < nl; l++)
                Drow[l] += t * Crow[l];
        }
    }
}
