```c
#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the i-th row's lower triangle (including diagonal) by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Accumulate alpha * (A[i,:] * A[j,:]^T) for j <= i
        for (long k = 0; k < m; k++) {
            double a_i_k = alpha * A[i * m + k];
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += a_i_k * A[j * m + k];
            }
        }
    }
}
