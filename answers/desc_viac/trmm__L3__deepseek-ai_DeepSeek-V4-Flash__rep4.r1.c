#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Compute B = alpha * A^T * B
    // A is m x m unit lower triangular, stored row-major.
    // A[i][i] is taken as 1, only A[k][i] for k > i are used.
    // B is m x n, row-major.
    
    for (long i = 0; i < m; ++i) {
        for (long j = 0; j < n; ++j) {
            double sum = B[i * n + j];  // diagonal term: A[i][i] = 1
            // Sum over k < i: A[k][i] * B[k][j]
            for (long k = 0; k < i; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
