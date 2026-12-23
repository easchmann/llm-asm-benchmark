#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    /*
     * Compute D = alpha * A * B * C + beta * D
     * where:
     *   A is ni x nk
     *   B is nk x nj
     *   C is nj x nl
     *   D is ni x nl
     *   tmp is ni x nj (scratch)
     *
     * All matrices are stored row-major.
     *
     * Step 1: tmp = alpha * A * B  (ni x nj)
     * Step 2: D = tmp * C + beta * D  (ni x nl)
     */
    
    long i, j, k, l;
    
    /* Step 1: Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                /* A[i][k] is at A[i*nk + k] */
                /* B[k][j] is at B[k*nj + j] */
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }
    
    /* Step 2: Compute D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l] */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            double sum = 0.0;
            for (j = 0; j < nj; j++) {
                /* tmp[i][j] is at tmp[i*nj + j] */
                /* C[j][l] is at C[j*nl + l] */
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = sum + beta * D[i * nl + l];
        }
    }
}
