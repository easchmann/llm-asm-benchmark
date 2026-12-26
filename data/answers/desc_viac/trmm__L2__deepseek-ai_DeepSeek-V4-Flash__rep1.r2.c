#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Compute B = alpha * A^T * B
    // Process rows from top to bottom
    // When computing row i, rows > i still have original values
    
    for (long i = 0; i < m; ++i) {
        for (long j = 0; j < n; ++j) {
            // Diagonal term: A(i,i) = 1 (implied)
            double sum = B[i * n + j];
            
            // Add contributions from k > i
            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }
            
            B[i * n + j] = alpha * sum;
        }
    }
}
