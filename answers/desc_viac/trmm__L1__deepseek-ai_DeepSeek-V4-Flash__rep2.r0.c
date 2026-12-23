#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Process rows from bottom to top to enable in-place updates
    for (long i = m - 1; i >= 0; i--) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j];
            for (long k = i + 1; k < m; k++) {
                // A[k][i] is below diagonal (k > i)
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
