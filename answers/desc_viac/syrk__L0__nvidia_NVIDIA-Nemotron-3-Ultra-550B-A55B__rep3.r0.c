#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        // Scale the lower triangle of row i by beta
        for (long j = 0; j <= i; j++) {
            C[i * n + j] *= beta;
        }
        // Add alpha * A[i, k] * A[j, k] for each k
        for (long k = 0; k < m; k++) {
            double aik = A[i * m + k];
            if (aik == 0.0) continue;
            for (long j = 0; j <= i; j++) {
                C[i * n + j] += alpha * aik * A[j * m + k];
            }
        }
    }
}
