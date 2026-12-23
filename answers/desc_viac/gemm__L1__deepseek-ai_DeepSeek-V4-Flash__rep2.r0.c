```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        // Scale row i of C by beta
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }
        // Add alpha * A[i][k] * B[k][*] to row i of C for each k
        for (long k = 0; k < nk; ++k) {
            double a_val = alpha * A[i * nk + k];
            if (a_val != 0.0) { // Optional: skip if zero to improve performance
                const double *B_row = &B[k * nj];
                double *C_row = &C[i * nj];
                for (long j = 0; j < nj; ++j) {
                    C_row[j] += a_val * B_row[j];
                }
            }
        }
    }
}
