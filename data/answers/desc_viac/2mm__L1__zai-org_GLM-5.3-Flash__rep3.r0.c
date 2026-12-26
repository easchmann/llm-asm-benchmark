#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k;

    /* tmp <- alpha * A * B */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *Trow = tmp + i * nj;

        /* Initialize tmp row: first column accumulate, then rest */
        for (j = 0; j < nj; j++)
            Trow[j] = 0.0;

        /* Loop order i-k-j for good memory locality on B rows */
        for (k = 0; k < nk; k++) {
            const double a = Arow[k];
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Trow[j] += a * Brow[j];
        }

        if (alpha != 1.0) {
            for (j = 0; j < nj; j++)
                Trow[j] *= alpha;
        }
    }

    /* D <- beta * D + tmp * C */
    for (i = 0; i < ni; i++) {
        const double *Trow = tmp + i * nj;
        double *Drow = D + i * nl;

        if (beta == 0.0) {
            for (j = 0; j < nl; j++)
                Drow[j] = 0.0;
        } else if (beta != 1.0) {
            for (j = 0; j < nl; j++)
                Drow[j] *= beta;
        }

        for (k = 0; k < nj; k++) {
            const double t = Trow[k];
            const double *Crow = C + k * nl;
            for (j = 0; j < nl; j++)
                Drow[j] += t * Crow[j];
        }
    }
}
