void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k;

    /* E = A * B  (ni x nk) * (nk x nj) */
    for (i = 0; i < ni * nj; i++)
        E[i] = 0.0;
    for (i = 0; i < ni; i++) {
        double *erow = E + i * nj;
        const double *arow = A + i * nk;
        for (k = 0; k < nk; k++) {
            double a = arow[k];
            const double *brow = B + k * nj;
            for (j = 0; j < nj; j++)
                erow[j] += a * brow[j];
        }
    }

    /* F = C * D  (nj x nm) * (nm x nl) */
    for (i = 0; i < nj * nl; i++)
        F[i] = 0.0;
    for (i = 0; i < nj; i++) {
        double *frow = F + i * nl;
        const double *crow = C + i * nm;
        for (k = 0; k < nm; k++) {
            double c = crow[k];
            const double *drow = D + k * nl;
            for (j = 0; j < nl; j++)
                frow[j] += c * drow[j];
        }
    }

    /* G = E * F  (ni x nj) * (nj x nl) */
    for (i = 0; i < ni * nl; i++)
        G[i] = 0.0;
    for (i = 0; i < ni; i++) {
        double *grow = G + i * nl;
        const double *erow = E + i * nj;
        for (k = 0; k < nj; k++) {
            double e = erow[k];
            const double *frow = F + k * nl;
            for (j = 0; j < nl; j++)
                grow[j] += e * frow[j];
        }
    }
}
