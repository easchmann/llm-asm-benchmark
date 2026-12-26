#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the lower triangle of row i by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Accumulate alpha * (A[i,:] * A[j,:]) for each j <= i
        for (long k = 0; k < m; k++) {
            double aik = alpha * A[i * m + k];
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += aik * A[j * m + k];
            }
        }
    }
}
