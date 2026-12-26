#include <stddef.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    long i, j, k;
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            C[i * nj + j] = alpha * sum + beta * C[i * nj + j];
        }
    }
}
