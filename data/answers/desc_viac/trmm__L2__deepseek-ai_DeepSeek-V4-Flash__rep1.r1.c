#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Compute B = alpha * A^T * B
    // A is m x m unit lower triangular (only strictly lower part stored, diagonal implied 1)
    // A^T is upper triangular with unit diagonal, so we process rows from bottom to top
    // to allow in-place update of B without needing a temporary copy.
    
    for (long i = m - 1; i >= 0; --i) {
        for (long j = 0; j < n; ++j) {
            // Start with the diagonal term: A^T(i,i) = A(i,i) = 1 (implied)
            double sum = B[i * n + j];
            
            // Add contributions from k > i (strictly upper part of A^T)
            // These correspond to A(k,i) for k > i, which are stored in A
            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }
            
            // Scale by alpha and store result
            B[i * n + j] = alpha * sum;
        }
    }
}
