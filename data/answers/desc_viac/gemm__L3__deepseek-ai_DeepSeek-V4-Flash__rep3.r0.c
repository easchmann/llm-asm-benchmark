```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // Scale C by beta first
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }
    
    // Compute alpha * A * B and add to C
    for (long i = 0; i < ni; i++) {
        for (long k = 0; k < nk; k++) {
            double a_ik = A[i * nk + k];
            if (a_ik != 0.0) {  // Skip zero entries for potential performance gain
                double alpha_a = alpha * a_ik;
                const double *B_row = &B[k * nj];
                double *C_row = &C[i * nj];
                for (long j = 0; j < nj; j++) {
                    C_row[j] += alpha_a * B_row[j];
                }
            }
        }
    }
}
