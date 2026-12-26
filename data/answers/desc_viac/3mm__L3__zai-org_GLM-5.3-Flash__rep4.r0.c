/* mm3.c
 *
 * Computes G = (A*B) * (C*D) using E and F as scratch space for the
 * two intermediate products:
 *   E = A * B   (ni x nk) * (nk x nj)  ->  ni x nj
 *   F = C * D   (nj x nm) * (nm x nl)  ->  nj x nl
 *   G = E * F   (ni x nj) * (nj x nl)  ->  ni x nl
 *
 * All matrices are row-major.
 */

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B : (ni x nk) * (nk x nj) */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *Erow = E + i * nj;

        /* zero the destination row */
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;

        /* accumulate rank-1 updates along k */
        for (k = 0; k < nk; k++) {
            const double aik = Arow[k];
            if (aik == 0.0)
                continue;
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += aik * Brow[j];
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) */
    for (i = 0; i < nj; i++) {
        const double *Crow = C + i * nm;
        double *Frow = F + i * nl;

        for (j = 0; j < nl; j++)
            Frow[j] = 0.0;

        for (k = 0; k < nm; k++) {
            const double cik = Crow[k];
            if (cik == 0.0)
                continue;
            const double *Drow = D + k * nl;
            for (j = 0; j < nl; j++)
                Frow[j] += cik * Drow[j];
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) */
    for (i = 0; i < ni; i++) {
        const double *Erow = E + i * nj;
        double *Grow = G + i * nl;

        for (j = 0; j < nl; j++)
            Grow[j] = 0.0;

        for (k = 0; k < nj; k++) {
            const double eik = Erow[k];
            if (eik == 0.0)
                continue;
            const double *Frow = F + k * nl;
            for (j = 0; j < nl; j++)
                Grow[j] += eik * Frow[j];
        }
    }
}
