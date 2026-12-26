#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // A is unit lower triangular, only below diagonal used.
    // A[i][j] is at A[i * m + j] (but we only use for i > j).
    
    for (long i = 0; i < m; i++) {
        for (long j = 0; j < n; j++) {
            double sum = 0.0;
            // sum over k > i of A[k][i] * B[k][j]
            for (long k = i + 1; k < m; k++) {
                // A[k][i] is at index k*m + i (since row-major, col major order)
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
