#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // If beta is exactly 0, we can skip the initial multiplication
    if (beta == 0.0) {
        for (long i = 0; i < ni; i++) {
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] = 0.0;
            }
        }
    } else {
        for (long i = 0; i < ni; i++) {
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] *= beta;
            }
        }
    }

    // Main computation loop
    if (alpha != 0.0) {
        // Loop order: i, k, j for better cache locality on A and B
        for (long i = 0; i < ni; i++) {
            for (long k = 0; k < nk; k++) {
                double a_ik = alpha * A[i * nk + k];
                if (a_ik != 0.0) {
                    const double *B_row = &B[k * nj];
                    double *C_row = &C[i * nj];
                    for (long j = 0; j < nj; j++) {
                        C_row[j] += a_ik * B_row[j];
                    }
                }
            }
        }
    }
}
