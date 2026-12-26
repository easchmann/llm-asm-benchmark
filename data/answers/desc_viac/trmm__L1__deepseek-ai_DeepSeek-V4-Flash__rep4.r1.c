#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // Process rows from bottom to top because each row depends on rows below it.
    for (long i = m - 1; i >= 0; --i) {
        for (long j = 0; j < n; ++j) {
            double sum = 0.0;
            // Sum over k = i+1 .. m-1 of A[k][i] * B[k][j]
            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = alpha * (B[i * n + j] + sum);
        }
    }
}
