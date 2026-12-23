```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // For each row of A and C
    for (long i = 0; i < ni; ++i) {
        // For each column of B and C
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            // Dot product of A[i][*] and B[*][j]
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            // Update C[i][j] = beta * C[i][j] + alpha * sum
            C[i * nj + j] = beta * C[i * nj + j] + alpha * sum;
        }
    }
}
