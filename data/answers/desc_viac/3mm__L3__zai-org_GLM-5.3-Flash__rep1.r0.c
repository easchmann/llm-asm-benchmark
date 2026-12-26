#include <stddef.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B : A is ni x nk, B is nk x nj, E is ni x nj */
    for (i = 0; i < ni; i++) {
        double *Erow = E + i * nj;
        const double *Arow = A + i * nk;

        /* zero row of E */
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            double a = Arow[k];
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C * D : C is nj x nm, D is nm x nl, F is nj x nl */
    for (i = 0; i < nj; i++) {
        double *Frow = F + i * nl;
        const double *Crow = C + i * nm;

        /* zero row of F */
        for (j = 0; j < nl; j++)
            Frow[j] = 0.0;

        for (k = 0; k < nm; k++) {
            double c = Crow[k];
            const double *Drow = D + k * nl;
            for (j = 0; j < nl; j++)
                Frow[j] += c * Drow[j];
        }
    }

    /* G = E * F : E is ni x nj, F is nj x nl, G is ni x nl */
    for (i = 0; i < ni; i++) {
        double *Grow = G + i * nl;
        const double *Erow = E + i * nj;

        /* zero row of G */
        for (j = 0; j < nl; j++)
            Grow[j] = 0.0;

        for (k = 0; k < nj; k++) {
            double e = Erow[k];
            const double *Frow = F + k * nl;
            for (j = 0; j < nl; j++)
                Grow[j] += e * Frow[j];
        }
    }
}
