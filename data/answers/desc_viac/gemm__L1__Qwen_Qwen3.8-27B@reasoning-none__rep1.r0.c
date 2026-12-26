#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }
    
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k];
            if (a_ik == 0.0) continue;
            for (long j = 0; j < nj; j++) {
                C[i * nj + j] += alpha * a_ik * B[k * nj + j];
            }
        }
    }
}
