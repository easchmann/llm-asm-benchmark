#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /*
     * Compute: D = alpha * ((A * B) * C) + beta * D
     *
     * A is ni x nk
     * B is nk x nj
     * C is nj x nl
     * D is ni x nl (input and output)
     * tmp is ni x nj (scratch space for intermediate A*B)
     *
     * All matrices are stored row-major.
     *
     * Step 1: Compute tmp = A * B  (ni x nj)
     * Step 2: Compute temp2 = tmp * C  (ni x nl) -- but we can combine with scaling
     * Step 3: D = alpha * (tmp * C) + beta * D
     */
    
    /* Step 1: Compute tmp[i][j] = sum_k A[i][k] * B[k][j] */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }
    
    /* Step 2: Update D: D[i][l] = beta * D[i][l] + alpha * (tmp * C)[i][l] */
    for (long i = 0; i < ni; i++) {
        for (long l = 0; l < nl; l++) {
            double sum = 0.0;
            for (long j = 0; j < nj; j++) {
                sum += tmp[i * nj + j] * C[j * nl + l];
            }
            D[i * nl + l] = beta * D[i * nl + l] + alpha * sum;
        }
    }
}
