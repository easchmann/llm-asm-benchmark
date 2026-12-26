```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // If alpha is zero, we can skip the matrix multiplication
    if (alpha == 0.0) {
        // Just scale C by beta
        for (long i = 0; i < ni * nj; ++i) {
            C[i] *= beta;
        }
        return;
    }

    // For each row of C (and A)
    for (long i = 0; i < ni; ++i) {
        // For each column of C (and B)
        for (long j = 0; j < nj; ++j) {
            // Compute the dot product of row i of A and column j of B
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            // Update C[i,j] = alpha * sum + beta * C[i,j]
            C[i * nj + j] = alpha * sum + beta * C[i * nj + j];
        }
    }
}
