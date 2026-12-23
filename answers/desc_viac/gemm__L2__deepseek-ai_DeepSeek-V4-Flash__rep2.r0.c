```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // Handle the special cases where alpha or beta are zero to avoid unnecessary computations
    if (alpha == 0.0) {
        if (beta == 0.0) {
            // C = 0, so set all elements to 0
            for (long i = 0; i < ni; ++i) {
                for (long j = 0; j < nj; ++j) {
                    C[i * nj + j] = 0.0;
                }
            }
        } else {
            // C = beta * C
            for (long i = 0; i < ni; ++i) {
                for (long j = 0; j < nj; ++j) {
                    C[i * nj + j] = beta * C[i * nj + j];
                }
            }
        }
        return;
    }

    if (beta == 0.0) {
        // C = alpha * A * B
        for (long i = 0; i < ni; ++i) {
            for (long j = 0; j < nj; ++j) {
                double sum = 0.0;
                for (long k = 0; k < nk; ++k) {
                    sum += A[i * nk + k] * B[k * nj + j];
                }
                C[i * nj + j] = alpha * sum;
            }
        }
        return;
    }

    // General case: C = alpha * A * B + beta * C
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            C[i * nj + j] = alpha * sum + beta * C[i * nj + j];
        }
    }
}
