#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    long i, j, k;

    /* Compute E = A * B */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            E[i * nj + j] = 0.0;
            for (k = 0; k < nk; k++)
                E[i * nj + j] += A[i * nk + k] * B[k * nj + j];
        }
    }

    /* Compute F = C * D */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++) {
            F[i * nl + j] = 0.0;
            for (k = 0; k < nm; k++)
                F[i * nl + j] += C[i * nm + k] * D[k * nl + j];
        }
    }

    /* Compute G = E * F */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++) {
            G[i * nl + j] = 0.0;
            for (k = 0; k < nj; k++)
                G[i * nl + j] += E[i * nj + k] * F[k * nl + j];
        }
    }
}
