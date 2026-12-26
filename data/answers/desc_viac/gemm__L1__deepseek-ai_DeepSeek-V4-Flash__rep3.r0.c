```c
#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B) {
    // For each row of C
    for (long i = 0; i < ni; ++i) {
        // First, scale the entire row by beta
        double *c_row = C + i * nj;
        for (long j = 0; j < nj; ++j) {
            c_row[j] *= beta;
        }
        
        // Then, accumulate the alpha * A[i][k] * B[k][j] terms
        for (long k = 0; k < nk; ++k) {
            double a_ik = A[i * nk + k];
            if (a_ik != 0.0) {  // Optional optimization: skip if zero
                const double *b_row = B + k * nj;
                for (long j = 0; j < nj; ++j) {
                    c_row[j] += alpha * a_ik * b_row[j];
                }
            }
        }
    }
}
