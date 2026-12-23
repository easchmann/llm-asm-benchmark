#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nj) */
    for (i = 0; i < ni; i++) {
        const double *Ai = A + i * nk;
        double *Ei = E + i * nj;
        for (j = 0; j < nj; j++)
            Ei[j] = 0.0;
        for (k = 0; k < nk; k++) {
            double a = Ai[k];
            const double *Bk = B + k * nj;
            if (a != 0.0) {
                for (j = 0; j < nj; j++)
                    Ei[j] += a * Bk[j];
            }
        }
    }

    /* F = C * D  (nj x nl) */
    for (i = 0; i < nj; i++) {
        const double *Ci = C + i * nm;
        double *Fi = F + i * nl;
        for (j = 0; j < nl; j++)
            Fi[j] = 0.0;
        for (k = 0; k < nm; k++) {
            double c = Ci[k];
            const double *Dk = D + k * nl;
            if (c != 0.0) {
                for (j = 0; j < nl; j++)
                    Fi[j] += c * Dk[j];
            }
        }
    }

    /* G = E * F  (ni x nl) */
    for (i = 0; i < ni; i++) {
        const double *Ei = E + i * nj;
        double *Gi = G + i * nl;
        for (j = 0; j < nl; j++)
            Gi[j] = 0.0;
        for (k = 0; k < nj; k++) {
            double e = Ei[k];
            const double *Fk = F + k * nl;
            if (e != 0.0) {
                for (j = 0; j < nl; j++)
                    Gi[j] += e * Fk[j];
            }
        }
    }
}
