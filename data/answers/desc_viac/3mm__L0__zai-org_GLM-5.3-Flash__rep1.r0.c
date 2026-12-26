#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nj); loops reordered for cache-friendly access */
    for (i = 0; i < ni; i++)
        for (j = 0; j < nj; j++)
            E[i * nj + j] = 0.0;
    for (i = 0; i < ni; i++) {
        const double *Ai = A + i * nk;
        double *Ei = E + i * nj;
        for (k = 0; k < nk; k++) {
            const double a = Ai[k];
            if (a != 0.0) {
                const double *Bk = B + k * nj;
                for (j = 0; j < nj; j++)
                    Ei[j] += a * Bk[j];
            }
        }
    }

    /* F = C * D  (nj x nl) */
    for (i = 0; i < nj; i++)
        for (j = 0; j < nl; j++)
            F[i * nl + j] = 0.0;
    for (i = 0; i < nj; i++) {
        const double *Ci = C + i * nm;
        double *Fi = F + i * nl;
        for (k = 0; k < nm; k++) {
            const double c = Ci[k];
            if (c != 0.0) {
                const double *Dk = D + k * nl;
                for (j = 0; j < nl; j++)
                    Fi[j] += c * Dk[j];
            }
        }
    }

    /* G = E * F  (ni x nl) */
    for (i = 0; i < ni; i++)
        for (j = 0; j < nl; j++)
            G[i * nl + j] = 0.0;
    for (i = 0; i < ni; i++) {
        const double *Ei = E + i * nj;
        double *Gi = G + i * nl;
        for (k = 0; k < nj; k++) {
            const double e = Ei[k];
            if (e != 0.0) {
                const double *Fk = F + k * nl;
                for (j = 0; j < nl; j++)
                    Gi[j] += e * Fk[j];
            }
        }
    }
}
