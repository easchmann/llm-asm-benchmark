#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k, l, m;

    /* E = A * B  (ni x nj) */
    for (i = 0; i < ni; i++) {
        double *Ei = E + i * nj;
        const double *Ai = A + i * nk;
        for (j = 0; j < nj; j++)
            Ei[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double a = Ai[k];
            const double *Bk = B + k * nj;
            for (j = 0; j < nj; j++)
                Ei[j] += a * Bk[j];
        }
    }

    /* F = C * D  (nj x nl) */
    for (j = 0; j < nj; j++) {
        double *Fj = F + j * nl;
        const double *Cj = C + j * nm;
        for (l = 0; l < nl; l++)
            Fj[l] = 0.0;
        for (m = 0; m < nm; m++) {
            const double c = Cj[m];
            const double *Dm = D + m * nl;
            for (l = 0; l < nl; l++)
                Fj[l] += c * Dm[l];
        }
    }

    /* G = E * F  (ni x nl) */
    for (i = 0; i < ni; i++) {
        double *Gi = G + i * nl;
        const double *Ei = E + i * nj;
        for (l = 0; l < nl; l++)
            Gi[l] = 0.0;
        for (j = 0; j < nj; j++) {
            const double e = Ei[j];
            const double *Fj = F + j * nl;
            for (l = 0; l < nl; l++)
                Gi[l] += e * Fj[l];
        }
    }
}
