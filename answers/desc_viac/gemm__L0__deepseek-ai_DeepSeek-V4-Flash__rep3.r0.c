```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // First, scale C by beta
    for (long i = 0; i < ni; i++) {
        long i_nj = i * nj;
        for (long j = 0; j < nj; j++) {
            C[i_nj + j] *= beta;
        }
    }
    
    // Then, add alpha * A * B to C
    for (long i = 0; i < ni; i++) {
        long i_nk = i * nk;
        long i_nj = i * nj;
        for (long k = 0; k < nk; k++) {
            double a_ik = alpha * A[i_nk + k];
            if (a_ik != 0.0) {
                long k_nj = k * nj;
                for (long j = 0; j < nj; j++) {
                    C[i_nj + j] += a_ik * B[k_nj + j];
                }
            }
        }
    }
}
