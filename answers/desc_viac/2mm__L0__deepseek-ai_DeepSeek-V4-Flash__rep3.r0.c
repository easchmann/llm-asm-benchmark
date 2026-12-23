#include <math.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D) {
    // First loop: compute tmp = alpha * A * B
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            // Use local variable to accumulate to avoid repeated memory access
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            tmp[i * nj + j] = alpha * sum;
        }
    }
    
    // Second loop: D = beta * D + tmp * C
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = 0.0;
            long indexD = i * nl + j;
            D[indexD] *= beta; // apply beta to original value
            
            // Accumulate tmp * C
            for (long k = 0; k < nj; k++) {
                sum += tmp[i * nj + k] * C[k * nl + j];
            }
            D[indexD] += sum;
        }
    }
}
