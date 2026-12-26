#include <stddef.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long i = 0; i < m; ++i) {
        for (long k = 0; k < n; ++k) {
            double sum = B[i * n + k];  // diagonal contribution (implicit 1)
            for (long j = i + 1; j < m; ++j) {
                sum += A[j * m + i] * B[j * n + k];
            }
            B[i * n + k] = alpha * sum;
        }
    }
}
