#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
        for (long k = 0; k < nk; k++) {
            double a = A[i * nk + k];
            if (a != 0.0) {
                double a_alpha = alpha * a;
                const double *B_row = B + k * nj;
                double *C_row = C + i * nj;
                for (long j = 0; j < nj; j++) {
                    C_row[j] += a_alpha * B_row[j];
                }
            }
        }
    }
}
