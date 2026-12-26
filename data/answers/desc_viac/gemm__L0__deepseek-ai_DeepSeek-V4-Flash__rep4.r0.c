#include <math.h>

void gemm(long ni, long nj, long nk, double alpha, double beta, 
         double *C, const double *A, const double *B) {
    for (long i = 0; i < ni; i++) {
        long base_c = i * nj;
        long base_a = i * nk;
        
        // Apply beta scaling to row i of C
        for (long j = 0; j < nj; j++) {
            C[base_c + j] *= beta;
        }
        
        // Add alpha * A[i][k] * B[k][j] for each k
        for (long k = 0; k < nk; k++) {
            double a_ik = alpha * A[base_a + k];
            long base_b = k * nj;
            for (long j = 0; j < nj; j++) {
                C[base_c + j] += a_ik * B[base_b + j];
            }
        }
    }
}
