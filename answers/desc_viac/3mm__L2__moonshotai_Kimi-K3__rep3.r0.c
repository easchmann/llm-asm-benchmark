/*
 * mm3: G = (A * B) * (C * D)
 *
 * A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl,
 * E: ni x nj (scratch), F: nj x nl (scratch), G: ni x nl (output).
 * All matrices are stored row-major and do not overlap.
 */

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k, m;

    double *restrict e = E;
    const double *restrict a = A;
    const double *restrict b = B;
    double *restrict f = F;
    const double *restrict c = C;
    const double *restrict d = D;
    double *restrict g = G;

    /* E = A * B  (ni x nj) */
    for (i = 0; i < ni; i++) {
        double *erow = e + i * nj;
        for (j = 0; j < nj; j++)
            erow[j] = 0.0;
        for (k = 0; k < nk; k++) {
            double aik = a[i * nk + k];
            const double *brow = b + k * nj;
            for (j = 0; j < nj; j++)
                erow[j] += aik * brow[j];
        }
    }

    /* G = 0 */
    for (i = 0; i < ni; i++) {
        double *grow = g + i * nl;
        for (j = 0; j < nl; j++)
            grow[j] = 0.0;
    }

    /*
     * F = C * D  (nj x nl), then G += E(:,k) * F(k,:).
     * Row k of F is used immediately after it is computed,
     * which keeps it hot in cache.
     */
    for (k = 0; k < nj; k++) {
        double *frow = f + k * nl;
        const double *crow = c + k * nm;

        for (j = 0; j < nl; j++)
            frow[j] = 0.0;

        for (m = 0; m < nm; m++) {
            double ckm = crow[m];
            const double *drow = d + m * nl;
            for (j = 0; j < nl; j++)
                frow[j] += ckm * drow[j];
        }

        for (i = 0; i < ni; i++) {
            double eik = e[i * nj + k];
            double *grow = g + i * nl;
            for (j = 0; j < nl; j++)
                grow[j] += eik * frow[j];
        }
    }
}
