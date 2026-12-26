#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long j = 0; j < n; ++j) {
        for (long i = 0; i < m; ++i) {
            double sum = B[i * n + j];               // diagonal contribution (1 * B[i,j])
            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];  // A[k,i] * B[k,j] for k > i
            }
            B[i * n + j] = alpha * sum;
        }
    }
}
