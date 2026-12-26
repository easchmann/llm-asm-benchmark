#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nk) * (nk x nj) -> ni x nj */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            E[i*nj + j] = 0.0;
        }
        for (k = 0; k < nk; k++) {
            const double aik = A[i*nk + k];
            const double *Brow = B + k*nj;
            double *Erow = E + i*nj;
            for (j = 0; j < nj; j++) {
                Erow[j] += aik * Brow[j];
            }
        }
    }

    /* F = C * D  (nj x nm) * (nm x nl) -> nj x nl */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++) {
            F[i*nl + j] = 0.0;
        }
        for (k = 0; k < nm; k++) {
            const double cik = C[i*nm + k];
            const double *Drow = D + k*nl;
            double *Frow = F + i*nl;
            for (j = 0; j < nl; j++) {
                Frow[j] += cik * Drow[j];
            }
        }
    }

    /* G = E * F  (ni x nj) * (nj x nl) -> ni x nl */
    for (i = 0; i < ni; i++) {
        double *Grow = G + i*nl;
        for (j = 0; j < nl; j++) {
            Grow[j] = 0.0;
        }
        for (k = 0; k < nj; k++) {
            const double eik = E[i*nj + k];
            const double *Frow = F + k*nl;
            for (j = 0; j < nl; j++) {
                Grow[j] += eik * Frow[j];
            }
        }
    }
}
