#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k, l, m;

    /* E = A * B : (ni x nk) * (nk x nj) -> (ni x nj) */
    for (i = 0; i < ni; i++) {
        double *Erow = E + i * nj;
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;
        const double *Arow = A + i * nk;
        for (k = 0; k < nk; k++) {
            double a = Arow[k];
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) -> (nj x nl) */
    for (i = 0; i < nj; i++) {
        double *Frow = F + i * nl;
        for (l = 0; l < nl; l++)
            Frow[l] = 0.0;
        const double *Crow = C + i * nm;
        for (m = 0; m < nm; m++) {
            double c = Crow[m];
            const double *Drow = D + m * nl;
            for (l = 0; l < nl; l++)
                Frow[l] += c * Drow[l];
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) -> (ni x nl) */
    for (i = 0; i < ni; i++) {
        double *Grow = G + i * nl;
        for (l = 0; l < nl; l++)
            Grow[l] = 0.0;
        const double *Erow = E + i * nj;
        for (j = 0; j < nj; j++) {
            double e = Erow[j];
            const double *Frow = F + j * nl;
            for (l = 0; l < nl; l++)
                Grow[l] += e * Frow[l];
        }
    }
}
