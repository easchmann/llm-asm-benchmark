#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Since A is unit lower triangular, A^T is unit upper triangular:
    // A^T(i, j) = A(j, i). For i < j, A^T(i, j) = 0 (upper triangular).
    // Diagonal of A^T is 1 (since A's diagonal is 1).
    // So for each column j of B, the result is:
    // B_out(i, j) = alpha * ( B_in(i, j) + sum_{k > i} A(k, i) * B_in(k, j) )
    // where k > i and A is lower triangular, so A(k, i) is used.
    // We process columns of B from bottom to top to allow in-place update.
    for (long j = 0; j < n; j++) {
        // Process row i from m-1 down to 0
        for (long i = m - 1; i >= 0; i--) {
            double sum = 0.0;
            // Compute sum over k = i+1 .. m-1 of A(k, i) * B(k, j)
            // A is row-major: A[k*m + i] (since A is m x m)
            // B is row-major: B[k*n + j]
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            // B(i, j) = alpha * (B(i, j) + sum)
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
