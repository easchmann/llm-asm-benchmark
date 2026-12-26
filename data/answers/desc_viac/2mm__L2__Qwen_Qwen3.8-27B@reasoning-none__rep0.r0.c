#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /*
     * Compute D = alpha * A * B * C + beta * D
     * where:
     *   A is ni x nk
     *   B is nk x nj
     *   C is nj x nl
     *   D is ni x nl
     *   tmp is ni x nj (scratch space for intermediate product A*B)
     *
     * All matrices are stored in row-major order.
     *
     * Strategy:
     *   1. Compute tmp = alpha * A * B  (ni x nj)
     *   2. Compute D = tmp * C + beta * D  (ni x nl)
     */

    long i, j, k, l;

    /* Step 1: tmp = alpha * A * B */
    /* A is ni x nk, B is nk x nj, so (A*B) is ni x nj */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* Step 2: D = tmp * C + beta * D */
    /* tmp is ni x nj, C is nj x nl, so (tmp*C) is ni x nl */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            double sum = 0.0;
            for (j = 0; j < nj; j++) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = sum + beta * D[i * nl + l];
        }
    }
}
