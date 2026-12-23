#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // Scale C by beta first
    if (beta != 1.0) {
        for (long i = 0; i < ni * nj; ++i) {
            C[i] *= beta;
        }
    }
    
    // Compute alpha * A * B and add to C
    // Note: if beta == 0, we should not use old C values, but since we already multiplied by beta (which is 0), it's fine.
    if (alpha != 0.0) {
        for (long i = 0; i < ni; ++i) {
            const double* A_row = A + i * nk;
            double* C_row = C + i * nj;
            for (long k = 0; k < nk; ++k) {
                double a_ik = alpha * A_row[k];
                if (a_ik == 0.0) continue;
                const double* B_row = B + k * nj;
                for (long j = 0; j < nj; ++j) {
                    C_row[j] += a_ik * B_row[j];
                }
            }
        }
    }
}
