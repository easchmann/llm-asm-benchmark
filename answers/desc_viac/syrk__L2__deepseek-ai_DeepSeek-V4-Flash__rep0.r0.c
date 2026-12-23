#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    // Iterate over rows of C (lower triangle)
    for (long i = 0; i < n; ++i) {
        // For each row i, iterate over columns j from 0 to i (lower triangle)
        for (long j = 0; j <= i; ++j) {
            // Accumulate the dot product of A[i][*] and A[j][*]
            double sum = 0.0;
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            // Apply the update: C[i][j] = alpha * sum + beta * C[i][j]
            C[i * n + j] = alpha * sum + beta * C[i * n + j];
        }
        // The upper triangle (j > i) remains unchanged
    }
}
