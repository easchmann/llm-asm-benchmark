/*
 * mm3: G = (A * B) * (C * D)
 *
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl,
 * E: ni x nj, F: nj x nl, G: ni x nl (all row-major).
 *
 * E holds the intermediate A*B and F holds C*D.
 * Loop order i-k-j is used for row-major cache friendliness.
 */
void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B  (ni x nj) */
    for (long i = 0; i < ni; ++i) {
        double *Ei = E + i * nj;
        const double *Ai = A + i * nk;
        long j, k;

        for (j = 0; j < nj; ++j)
            Ei[j] = 0.0;
        for (k = 0; k < nk; ++k) {
            const double a = Ai[k];
            const double *Bk = B + k * nj;
            for (j = 0; j < nj; ++j)
                Ei[j] += a * Bk[j];
        }
    }

    /* F = C * D  (nj x nl) */
    for (long i = 0; i < nj; ++i) {
        double *Fi = F + i * nl;
        const double *Ci = C + i * nm;
        long j, k;

        for (j = 0; j < nl; ++j)
            Fi[j] = 0.0;
        for (k = 0; k < nm; ++k) {
            const double c = Ci[k];
            const double *Dk = D + k * nl;
            for (j = 0; j < nl; ++j)
                Fi[j] += c * Dk[j];
        }
    }

    /* G = E * F  (ni x nl) */
    for (long i = 0; i < ni; ++i) {
        double *Gi = G + i * nl;
        const double *Ei = E + i * nj;
        long j, k;

        for (j = 0; j < nl; ++j)
            Gi[j] = 0.0;
        for (k = 0; k < nj; ++k) {
            const double e = Ei[k];
            const double *Fk = F + k * nl;
            for (j = 0; j < nl; ++j)
                Gi[j] += e * Fk[j];
        }
    }
}
