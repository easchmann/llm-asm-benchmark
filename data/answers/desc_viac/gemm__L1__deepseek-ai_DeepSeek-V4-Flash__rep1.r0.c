#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; ++i) {
        // Scale the current row of C by beta
        long i_nj = i * nj;
        for (long j = 0; j < nj; ++j) {
            C[i_nj + j] *= beta;
        }
        
        // For each k, accumulate alpha * A[i][k] * B[k][*] into C[i][*]
        for (long k = 0; k < nk; ++k) {
            double a_ik = alpha * A[i * nk + k];
            if (a_ik != 0.0) {
                const double *B_row = B + (long)k * nj;
                double *C_row = C + i_nj;
                for (long j = 0; j < nj; ++j) {
                    C_row[j] += a_ik * B_row[j];
                }
            }
        }
    }
}
