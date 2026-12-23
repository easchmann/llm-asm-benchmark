#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B : (ni x nk) * (nk x nj) -> (ni x nj) */
    for (i = 0; i < ni; i++) {
        double *erow = E + i * nj;
        const double *arow = A + i * nk;

        for (j = 0; j < nj; j++)
            erow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = arow[k];
            if (a != 0.0) {
                const double *brow = B + k * nj;
                for (j = 0; j < nj; j++)
                    erow[j] += a * brow[j];
            }
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) -> (nj x nl) */
    for (i = 0; i < nj; i++) {
        double *frow = F + i * nl;
        const double *crow = C + i * nm;

        for (j = 0; j < nl; j++)
            frow[j] = 0.0;

        for (k = 0; k < nm; k++) {
            double c = crow[k];
            if (c != 0.0) {
                const double *drow = D + k * nl;
                for (j = 0; j < nl; j++)
                    frow[j] += c * drow[j];
            }
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) -> (ni x nl) */
    for (i = 0; i < ni; i++) {
        double *grow = G + i * nl;
        const double *erow = E + i * nj;

        for (j = 0; j < nl; j++)
            grow[j] = 0.0;

        for (k = 0; k < nj; k++) {
            double e = erow[k];
            if (e != 0.0) {
                const double *frow = F + k * nl;
                for (j = 0; j < nl; j++)
                    grow[j] += e * frow[j];
            }
        }
    }
}
