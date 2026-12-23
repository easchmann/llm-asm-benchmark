#include <math.h>

#define MIN(a, b) ((a) < (b) ? (a) : (b))

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    const long BS = 64;

    /* ------------------------------------------------------------------
     * E = A * B            (E is ni x nj; A is ni x nk; B is nk x nj)
     * Loop order: i, k, j keeps all three streams Strided sequentially
     * over the contiguous dimension.  Zero E first, then accumulate a
     * rank-1 update per (i, k).
     * ------------------------------------------------------------------ */
    for (long i = 0; i < ni; i++) {
        double *Ei = E + i * nj;          /* row i of E */
        for (long j = 0; j < nj; j++)
            Ei[j] = 0.0;

        for (long kk = 0; kk < nk; kk += BS) {
            const long kend = MIN(kk + BS, nk);
            for (long k = kk; k < kend; k++) {
                const double a = A[i * nk + k];
                const double *Bk = B + k * nj;   /* row k of B */
                for (long j = 0; j < nj; j++)
                    Ei[j] += a * Bk[j];
            }
        }
    }

    /* ------------------------------------------------------------------
     * F = C * D            (F is nj x nl; C is nj x nm; D is nm x nl)
     * ------------------------------------------------------------------ */
    for (long i = 0; i < nj; i++) {
        double *Fi = F + i * nl;          /* row i of F */
        for (long j = 0; j < nl; j++)
            Fi[j] = 0.0;

        const double *Ci = C + i * nm;    /* row i of C */
        for (long k = 0; k < nm; k++) {
            const double c = Ci[k];
            const double *Dk = D + k * nl;   /* row k of D */
            for (long j = 0; j < nl; j++)
                Fi[j] += c * Dk[j];
        }
    }

    /* ------------------------------------------------------------------
     * G = E * F            (G is ni x nl; E is ni x nj; F is nj x nl)
     * ------------------------------------------------------------------ */
    for (long i = 0; i < ni; i++) {
        double *Gi = G + i * nl;          /* row i of G */
        for (long j = 0; j < nl; j++)
            Gi[j] = 0.0;

        const double *Ei = E + i * nj;    /* row i of E */
        for (long jj = 0; jj < nl; jj += BS) {
            const long jend = MIN(jj + BS, nl);
            for (long k = 0; k < nj; k++) {
                const double e = Ei[k];
                const double *Fk = F + k * nl;   /* row k of F */
                for (long j = jj; j < jend; j++)
                    Gi[j] += e * Fk[j];
            }
        }
    }
}
