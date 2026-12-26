#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; ++i) {
        // Process row i
        for (long j = 0; j <= i; ++j) {
            double sum = 0.0;
            // Compute dot product of row i and row j of A
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] = beta * C[i * n + j] + alpha * sum;
        }
    }
}
