```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        // Scale row i of C by beta
        for (long j = 0; j < nj; ++j) {
            C[i * nj + j] *= beta;
        }
        // For each k, accumulate alpha * A[i][k] * B[k][*] into row i of C
        for (long k = 0; k < nk; ++k) {
            double a_ik = alpha * A[i * nk + k];
            if (a_ik != 0.0) { // optional guard, but fine for correctness
                const double *B_row = &B[k * nj];
                double *C_row = &C[i * nj];
                for (long j = 0; j < nj; ++j) {
                    C_row[j] += a_ik * B_row[j];
                }
            }
        }
    }
}
