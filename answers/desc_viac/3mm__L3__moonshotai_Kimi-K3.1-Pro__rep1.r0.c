void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    long i, j, k, l, m;

    /* E = A * B */
    for (i = 0; i < ni; ++i) {
        double *e = E + i * nj;

        for (j = 0; j < nj; ++j)
            e[j] = 0.0;

        for (k = 0; k < nk; ++k) {
            const double a = A[i * nk + k];
            const double *b = B + k * nj;

            for (j = 0; j < nj; ++j)
                e[j] += a * b[j];
        }
    }

    /* F = C * D */
    for (j = 0; j < nj; ++j) {
        double *f = F + j * nl;

        for (l = 0; l < nl; ++l)
            f[l] = 0.0;

        for (m = 0; m < nm; ++m) {
            const double c = C[j * nm + m];
            const double *d = D + m * nl;

            for (l = 0; l < nl; ++l)
                f[l] += c * d[l];
        }
    }

    /* G = E * F */
    for (i = 0; i < ni; ++i) {
        double *g = G + i * nl;

        for (l = 0; l < nl; ++l)
            g[l] = 0.0;

        for (j = 0; j < nj; ++j) {
            const double e = E[i * nj + j];
            const double *f = F + j * nl;

            for (l = 0; l < nl; ++l)
                g[l] += e * f[l];
        }
    }
}
