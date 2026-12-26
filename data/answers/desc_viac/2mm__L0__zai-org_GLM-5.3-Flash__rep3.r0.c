#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp := alpha * A * B  (ni x nk) * (nk x nj) -> (ni x nj) */
    for (long i = 0; i < ni; i++) {
        double *tmprow = tmp + i * nj;
        const double *Arow = A + i * nk;

        /* zero the row first */
        for (long j = 0; j < nj; j++)
            tmprow[j] = 0.0;

        /* accumulate over k: tmp[i][j] += alpha * A[i][k] * B[k][j] */
        for (long k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            if (a == 0.0)
                continue;
            const double *Brow = B + k * nj;
            for (long j = 0; j < nj; j++)
                tmprow[j] += a * Brow[j];
        }
    }

    /* D := beta * D + tmp * C  (ni x nj) * (nj x nl) -> (ni x nl) */
    for (long i = 0; i < ni; i++) {
        double *Drow = D + i * nl;
        const double *tmprow = tmp + i * nj;

        /* scale existing D by beta */
        for (long j = 0; j < nl; j++)
            Drow[j] *= beta;

        /* accumulate over k: D[i][j] += tmp[i][k] * C[k][j] */
        for (long k = 0; k < nj; k++) {
            const double t = tmprow[k];
            if (t == 0.0)
                continue;
            const double *Crow = C + k * nl;
            for (long j = 0; j < nl; j++)
                Drow[j] += t * Crow[j];
        }
    }
}
