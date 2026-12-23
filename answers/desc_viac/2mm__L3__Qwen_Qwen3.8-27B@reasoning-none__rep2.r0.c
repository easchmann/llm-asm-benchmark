#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /*
     * D = alpha * (A * B) * C + beta * D
     *
     * Step 1: tmp = A * B   (ni x nj)
     * Step 2: D = alpha * tmp * C + beta * D
     */
    
    long i, j, k, l;
    
    /* Step 1: Compute tmp = A * B
     * A is ni x nk, B is nk x nj, tmp is ni x nj
     * tmp[i][j] = sum_k A[i][k] * B[k][j]
     */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }
    
    /* Step 2: Compute D = alpha * tmp * C + beta * D
     * tmp is ni x nj, C is nj x nl, D is ni x nl
     * D[i][l] = alpha * sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
     */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            double sum = 0.0;
            for (j = 0; j < nj; j++) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = alpha * sum + beta * D[i * nl + l];
        }
    }
}
