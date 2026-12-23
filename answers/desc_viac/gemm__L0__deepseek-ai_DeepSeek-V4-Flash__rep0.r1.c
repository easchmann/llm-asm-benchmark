#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        long i_nj = i * nj;
        if (beta != 1.0) {
            for (long j = 0; j < nj; j++) {
                C[i_nj + j] *= beta;
            }
        }
        for (long k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k];
            if (a_ik != 0.0) {
                double alpha_a = alpha * a_ik;
                long k_nj = k * nj;
                for (long j = 0; j < nj; j++) {
                    C[i_nj + j] += alpha_a * B[k_nj + j];
                }
            }
        }
    }
}
