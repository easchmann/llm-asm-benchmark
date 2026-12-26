void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    long i, j, k;
    double t;

    /* E = A * B : E is ni x nj */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++)
            E[i * nj + j] = 0.0;
        for (k = 0; k < nk; k++) {
            t = A[i * nk + k];
            for (j = 0; j < nj; j++)
                E[i * nj + j] += t * B[k * nj + j];
        }
    }

    /* F = C * D : F is nj x nl */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++)
            F[i * nl + j] = 0.0;
        for (k = 0; k < nm; k++) {
            t = C[i * nm + k];
            for (j = 0; j < nl; j++)
                F[i * nl + j] += t * D[k * nl + j];
        }
    }

    /* G = E * F : G is ni x nl */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++)
            G[i * nl + j] = 0.0;
        for (k = 0; k < nj; k++) {
            t = E[i * nj + k];
            for (j = 0; j < nl; j++)
                G[i * nl + j] += t * F[k * nl + j];
        }
    }
}
