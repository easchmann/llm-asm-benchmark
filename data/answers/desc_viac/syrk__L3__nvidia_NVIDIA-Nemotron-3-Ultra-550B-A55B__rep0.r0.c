#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    // Scale the lower triangle of C by beta
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j <= i; ++j) {
            C[i * n + j] *= beta;
        }
    }

    // Compute alpha * A * A^T and add to lower triangle of C
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j <= i; ++j) {
            double sum = 0.0;
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] += alpha * sum;
        }
    }
}
