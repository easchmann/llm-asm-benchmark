#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    long i, j, k, l;

    /* tmp = alpha * (A * B), tmp is ni x nj */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *tmprow = tmp + i * nj;
        /* initialize tmp row: first column of B */
        {
            double a0 = Arow[0];
            const double *Brow = B + 0 * nj;
            for (j = 0; j < nj; j++)
                tmprow[j] = a0 * Brow[j];
        }
        /* accumulate remaining terms */
        for (k = 1; k < nk; k++) {
            double aik = Arow[k];
            if (aik == 0.0)
                continue;
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                tmprow[j] += aik * Brow[j];
        }
        /* scale by alpha */
        for (j = 0; j < nj; j++)
            tmprow[j] *= alpha;
    }

    /* D = beta * D + tmp * C, D is ni x nl, tmp is ni x nj, C is nj x nl */
    for (i = 0; i < ni; i++) {
        const double *tmprow = tmp + i * nj;
        double *Drow = D + i * nl;
        /* scale D row by beta */
        for (l = 0; l < nl; l++)
            Drow[l] *= beta;
        /* accumulate tmp * C into D */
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
