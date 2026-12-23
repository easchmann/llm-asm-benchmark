```c
#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // B = alpha * A^T * B, where A is unit lower triangular (only below diagonal stored)
    // A stored row-major: A[i*m + k] for i > k (strictly lower part)
    // B stored row-major: B[i*n + j]
    // We compute result row by row: for each i, B[i][j] = alpha * (sum_{k>=i} A[k][i] * B[k][j])
    // where A[k][i] is 1 for k==i, and stored A[k*m + i] for k>i.
    
    // Process rows from bottom to top to allow updating in place.
    for (long i = m - 1; i >= 0; --i) {
        // For row i, compute B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
        // First, the diagonal term (A[i][i] = 1) gives B[i][j] directly.
        // For k>i, A[k*m + i] is stored.
        // We'll accumulate sum over k>i first, then multiply by alpha and add to alpha * B[i][j]
        // But careful: we need to multiply the whole sum by alpha. So:
        // B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
        // For each column j:
        for (long j = 0; j < n; ++j) {
            double sum = B[i*n + j]; // diagonal term (A[i][i]=1) * B[i][j]
            for (long k = i + 1; k < m; ++k) {
                sum += A[k*m + i] * B[k*n + j]; // A[k][i] * B[k][j]
            }
            B[i*n + j] = alpha * sum;
        }
    }
}
