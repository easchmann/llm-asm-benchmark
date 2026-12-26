#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    // Iterate over rows of C
    for (long i = 0; i < n; ++i) {
        // Process only j <= i (lower triangle)
        for (long j = 0; j <= i; ++j) {
            double sum = 0.0;
            // Compute dot product of row i of A with row j of A
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            // Update C[i,j] using the formula
            C[i * n + j] = alpha * sum + beta * C[i * n + j];
        }
    }
}
