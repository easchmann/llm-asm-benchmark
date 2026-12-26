#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the lower triangle row i (including diagonal) by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Compute contribution from each column k of A
        for (long k = 0; k < m; k++) {
            // Get the A[i][k] value once
            double aik = A[i * m + k];
            // Update all j from 0 to i
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += alpha * aik * A[j * m + k];
            }
        }
    }
}
