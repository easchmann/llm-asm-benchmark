```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        long i_nj = i * nj;
        for (long j = 0; j < nj; j++) {
            C[i_nj + j] *= beta;
        }
        for (long k = 0; k < nk; k++) {
            double a_ik = alpha * A[i * nk + k];
            long k_nj = k * nj;
            for (long j = 0; j < nj; j++) {
                C[i_nj + j] += a_ik * B[k_nj + j];
            }
        }
    }
}
