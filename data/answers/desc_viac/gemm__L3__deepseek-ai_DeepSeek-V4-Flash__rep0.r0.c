```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            // Compute dot product of row i of A and column j of B
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            // Apply scaling: C[i*nj+j] = alpha * sum + beta * C[i*nj+j]
            C[i * nj + j] = alpha * sum + beta * C[i * nj + j];
        }
    }
}
