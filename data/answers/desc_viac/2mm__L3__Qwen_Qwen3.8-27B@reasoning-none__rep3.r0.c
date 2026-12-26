#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    /*
     * Compute: D = alpha * (A * B) * C + beta * D
     *
     * A: ni x nk
     * B: nk x nj
     * C: nj x nl
     * D: ni x nl
     * tmp: ni x nj (intermediate = A * B)
     *
     * Step 1: tmp = A * B
     * Step 2: tmp = alpha * tmp * C  (i.e., tmp = alpha * (tmp * C))
     * Step 3: D = beta * D + tmp
     */
    
    /* Step 1: Compute tmp = A * B
     * tmp is ni x nj
     * For each i in [0, ni), j in [0, nj):
     *   tmp[i][j] = sum over k of A[i][k] * B[k][j]
     */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = sum;
        }
    }
    
    /* Step 2: Compute D = beta * D + alpha * (tmp * C)
     * tmp * C: ni x nl
     * For each i in [0, ni), l in [0, nl):
     *   product[i][l] = sum over j of tmp[i][j] * C[j][l]
     * Then: D[i][l] = beta * D[i][l] + alpha * product[i][l]
     */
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
