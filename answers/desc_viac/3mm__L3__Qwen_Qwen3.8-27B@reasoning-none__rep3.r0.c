#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G) {
    /* E = A * B : E is ni x nj, A is ni x nk, B is nk x nj */
    /* F = C * D : F is nj x nl, C is nj x nm, D is nm x nl */
    /* G = E * F : G is ni x nl, E is ni x nj, F is nj x nl */

    long i, j, k;

    /* Compute E = A * B */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }

    /* Compute F = C * D */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++) {
            double sum = 0.0;
            for (k = 0; k < nm; k++) {
                sum += C[i * nm + k] * D[k * nl + j];
            }
            F[i * nl + j] = sum;
        }
    }

    /* Compute G = E * F */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++) {
            double sum = 0.0;
            for (k = 0; k < nj; k++) {
                sum += E[i * nj + k] * F[k * nl + j];
            }
            G[i * nl + j] = sum;
        }
    }
}
