#include <math.h>
#include <stddef.h>

/*
 * mm3: computes G = (A B)(C D)
 *
 * Dimensions:
 *   A: ni x nk
 *   B: nk x nj
 *   E: ni x nj  (scratch, holds A*B)
 *   C: nj x nm
 *   D: nm x nl
 *   F: nj x nl  (scratch, holds C*D)
 *   G: ni x nl  (output)
 *
 * All matrices are stored row-major.
 */
void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nk) * (nk x nj) -> ni x nj */
    for (i = 0; i < ni; i++) {
        const double *Ai = A + (size_t)i * (size_t)nk;
        double *Ei = E + (size_t)i * (size_t)nj;
        for (j = 0; j < nj; j++)
            Ei[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double a = Ai[k];
            if (a != 0.0) {
                const double *Bk = B + (size_t)k * (size_t)nj;
                for (j = 0; j < nj; j++)
                    Ei[j] += a * Bk[j];
            }
        }
    }

    /* F = C * D  (nj x nm) * (nm x nl) -> nj x nl */
    for (j = 0; j < nj; j++) {
        const double *Cj = C + (size_t)j * (size_t)nm;
        double *Fj = F + (size_t)j * (size_t)nl;
        for (i = 0; i < nl; i++)
            Fj[i] = 0.0;
        for (k = 0; k < nm; k++) {
            const double c = Cj[k];
            if (c != 0.0) {
                const double *Dk = D + (size_t)k * (size_t)nl;
                for (i = 0; i < nl; i++)
                    Fj[i] += c * Dk[i];
            }
        }
    }

    /* G = E * F  (ni x nj) * (nj x nl) -> ni x nl */
    for (i = 0; i < ni; i++) {
        const double *Ei = E + (size_t)i * (size_t)nj;
        double *Gi = G + (size_t)i * (size_t)nl;
        for (j = 0; j < nl; j++)
            Gi[j] = 0.0;
        for (k = 0; k < nj; k++) {
            const double e = Ei[k];
            if (e != 0.0) {
                const double *Fk = F + (size_t)k * (size_t)nl;
                for (j = 0; j < nl; j++)
                    Gi[j] += e * Fk[j];
            }
        }
    }
}
