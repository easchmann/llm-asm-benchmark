#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    /*
     * Compute C = alpha * A * B + beta * C
     *
     * A is ni x nk, row-major
     * B is nk x nj, row-major
     * C is ni x nj, row-major
     */
    long i, j, k;

    /* First, scale C by beta */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }

    /* Compute alpha * A * B and add to C */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            C[i * nj + j] += alpha * sum;
        }
    }
}
