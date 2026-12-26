#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B   (ni x nk) * (nk x nj) -> ni x nj
       Loop order i-k-j so inner loop strides contiguously over
       columns of B and E. E is zero-initialized first since it
       may be used as scratch and we accumulate into it. */
    for (i = 0; i < ni; i++) {
        double *Erow = E + i * nj;
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double a = A[i * nk + k];
            if (a == 0.0)
                continue;
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C * D   (nj x nm) * (nm x nl) -> nj x nl
       Same loop-order optimization; F may be scratch, so
       zero-initialize before accumulating. */
    for (i = 0; i < nj; i++) {
        double *Frow = F + i * nl;
        for (j = 0; j < nl; j++)
            Frow[j] = 0.0;
        for (k = 0; k < nm; k++) {
            const double c = C[i * nm + k];
            if (c == 0.0)
                continue;
            const double *Drow = D + k * nl;
            for (j = 0; j < nl; j++)
                Frow[j] += c * Drow[j];
        }
    }

    /* G = E * F   (ni x nj) * (nj x nl) -> ni x nl
       G is output-only with undefined initial contents, so each
       element is computed from scratch into a local accumulator. */
    for (i = 0; i < ni; i++) {
        double *Grow = G + i * nl;
        const double *Erow = E + i * nj;
        for (j = 0; j < nl; j++)
            Grow[j] = 0.0;
        for (k = 0; k < nj; k++) {
            const double e = Erow[k];
            if (e == 0.0)
                continue;
            const double *Frow = F + k * nl;
            for (j = 0; j < nl; j++)
                Grow[j] += e * Frow[j];
        }
    }
}
