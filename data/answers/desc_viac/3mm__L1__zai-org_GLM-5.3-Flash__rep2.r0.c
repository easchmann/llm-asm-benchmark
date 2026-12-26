#include <stddef.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, k, j, l, m;

    /* E <- A * B   (E is ni x nj, A is ni x nk, B is nk x nj) */
    for (i = 0; i < ni; i++) {
        double *Erow = E + (size_t)i * nj;
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;
        for (k = 0; k < nk; k++) {
            double a = A[(size_t)i * nk + k];
            const double *Brow = B + (size_t)k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F <- C * D   (F is nj x nl, C is nj x nm, D is nm x nl) */
    for (i = 0; i < nj; i++) {
        double *Frow = F + (size_t)i * nl;
        for (l = 0; l < nl; l++)
            Frow[l] = 0.0;
        for (m = 0; m < nm; m++) {
            double c = C[(size_t)i * nm + m];
            const double *Drow = D + (size_t)m * nl;
            for (l = 0; l < nl; l++)
                Frow[l] += c * Drow[l];
        }
    }

    /* G <- E * F   (G is ni x nl, E is ni x nj, F is nj x nl) */
    for (i = 0; i < ni; i++) {
        double *Grow = G + (size_t)i * nl;
        for (l = 0; l < nl; l++)
            Grow[l] = 0.0;
        for (k = 0; k < nj; k++) {
            double e = E[(size_t)i * nj + k];
            const double *Frow = F + (size_t)k * nl;
            for (l = 0; l < nl; l++)
                Grow[l] += e * Frow[l];
        }
    }
}
