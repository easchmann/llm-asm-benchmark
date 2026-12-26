```c
#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Compute B = alpha * A^T * B
    // A is m x m unit lower triangular (only lower part stored, diagonal implied 1)
    // B is m x n, overwritten with result
    
    // Process rows from bottom to top to allow in-place update of B
    // since A^T is upper triangular with unit diagonal
    
    for (long i = m - 1; i >= 0; --i) {
        // Compute for each column j
        for (long j = 0; j < n; ++j) {
            double sum = 0.0;
            // For row i of A^T: elements A^T(i,k) = A(k,i) for k >= i
            // Since A is unit lower triangular, A(k,i) = 0 for k < i, and 1 for k = i
            // So sum over k from i to m-1: A(k,i) * B(k,j)
            // But we need to be careful: A(k,i) for k > i are stored in A index k*m + i
            // For k = i, A(k,i) = 1 (unit diagonal, not stored)
            
            // First handle k = i (diagonal, value 1)
            sum = B[i * n + j];
            // Then handle k > i (strictly lower part of A, stored)
            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }
            // Multiply by alpha
            B[i * n + j] = alpha * sum;
        }
    }
}
