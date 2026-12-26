#include <stddef.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    /* E = A * B   (ni x nk) * (nk x nj) -> ni x nj */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++)
            E[i * nj + j] = 0.0;
        for (long k = 0; k < nk; k++) {
            double a = A[i * nk + k];
            if (a == 0.0)
                continue;
            const double *Brow = B + k * nj;
            double *Erow = E + i * nj;
            for (long j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C * D   (nj x nm) * (nm x nl) -> nj x nl */
    for (long i = 0; i < nj; i++) {
        for (long j = 0; j < nl; j++)
            F[i * nl + j] = 0.0;
        for (long k = 0; k < nm; k++) {
            double c = C[i * nm + k];
            if (c == 0.0)
                continue;
            const double *Drow = D + k * nl;
            double *Frow = F + i * nl;
            for (long j = 0; j < nl; j++)
                Frow[j] += c * Drow[j];
        }
    }

    /* G = E * F   (ni x nj) * (nj x nl) -> ni x nl */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++)
            G[i * nl + j] = 0.0;
        for (long k = 0; k < nj; k++) {
            double e = E[i * nj + k];
            if (e == 0.0)
                continue;
            const double *Frow = F + k * nl;
            double *Grow = G + i * nl;
            for (long j = 0; j < nl; j++)
                Grow[j] += e * Frow[j];
        }
    }
}
