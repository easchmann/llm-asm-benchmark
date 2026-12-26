void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    long i, j, k, l, m;

    /* E = A * B */
    for (i = 0; i < ni; ++i)
        for (j = 0; j < nj; ++j)
            E[i * nj + j] = 0.0;

    for (i = 0; i < ni; ++i) {
        for (k = 0; k < nk; ++k) {
            double a = A[i * nk + k];
            for (j = 0; j < nj; ++j)
                E[i * nj + j] += a * B[k * nj + j];
        }
    }

    /* F = C * D */
    for (j = 0; j < nj; ++j)
        for (l = 0; l < nl; ++l)
            F[j * nl + l] = 0.0;

    for (j = 0; j < nj; ++j) {
        for (m = 0; m < nm; ++m) {
            double c = C[j * nm + m];
            for (l = 0; l < nl; ++l)
                F[j * nl + l] += c * D[m * nl + l];
        }
    }

    /* G = E * F */
    for (i = 0; i < ni; ++i)
        for (l = 0; l < nl; ++l)
            G[i * nl + l] = 0.0;

    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nj; ++j) {
            double e = E[i * nj + j];
            for (l = 0; l < nl; ++l)
                G[i * nl + l] += e * F[j * nl + l];
        }
    }
}
