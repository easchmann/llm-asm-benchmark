#include <math.h>

void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    // Iterate over rows of C
    for (long i = 0; i < n; ++i) {
        // Process each column j from 0 to i (lower triangle including diagonal)
        for (long j = 0; j <= i; ++j) {
            // Compute dot product of row i and row j of A
            double sum = 0.0;
            for (long k = 0; k < m; ++k) {
                sum += A[i * m + k] * A[j * m + k];
            }
            
            // Update C[i][j] = beta * C[i][j] + alpha * sum
            // Note: C is row-major with n columns, so index = i*n + j
            C[i * n + j] = beta * C[i * n + j] + alpha * sum;
        }
    }
}
