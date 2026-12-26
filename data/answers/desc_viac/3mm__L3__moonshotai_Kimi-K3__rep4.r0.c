/* mm3: G = (A * B) * (C * D)
 *
 * A: ni x nk, B: nk x nj  ->  E: ni x nj
 * C: nj x nm, D: nm x nl  ->  F: nj x nl
 * G: ni x nl  =  E * F
 *
 * All matrices are stored row-major.
 */

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nk) * (nk x nj) -> (ni x nj) */
    for (i = 0; i < ni; ++i) {
        double *Ei = E + i * nj;
        const double *Ai = A + i * nk;

        for (j = 0; j < nj; ++j)
            Ei[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            double a = Ai[k];
            const double *Bk = B + k * nj;
            for (j = 0; j < nj; ++j)
                Ei[j] += a * Bk[j];
        }
    }

    /* F = C * D  (nj x nm) * (nm x nl) -> (nj x nl) */
    for (i = 0; i < nj; ++i) {
        double *Fi = F + i * nl;
        const double *Ci = C + i * nm;

        for (j = 0; j < nl; ++j)
            Fi[j] = 0.0;

        for (k = 0; k < nm; ++k) {
            double c = Ci[k];
            const double *Dk = D + k * nl;
            for (j = 0; j < nl; ++j)
                Fi[j] += c * Dk[j];
        }
    }

    /* G = E * F  (ni x nj) * (nj x nl) -> (ni x nl) */
    for (i = 0; i < ni; ++i) {
        double *Gi = G + i * nl;
        const double *Ei = E + i * nj;

        for (j = 0; j < nl; ++j)
            Gi[j] = 0.0;

        for (k = 0; k < nj; ++k) {
            double e = Ei[k];
            const double *Fk = F + k * nl;
            for (j = 0; j < nl; ++j)
                Gi[j] += e * Fk[j];
        }
    }
}
