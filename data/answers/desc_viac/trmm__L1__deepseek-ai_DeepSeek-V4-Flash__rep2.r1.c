#include <math.h>

void trmm(long m, long n, double alpha, const double *A, double *B) {
    // First pass: compute unscaled sums, processing rows from bottom to top
    for (long i = m - 1; i >= 0; i--) {
        for (long j = 0; j < n; j++) {
            double sum = B[i * n + j];
            for (long k = i + 1; k < m; k++) {
                sum += A[k * m + i] * B[k * n + j];
            }
            B[i * n + j] = sum; // store unscaled sum
        }
    }
    // Second pass: scale by alpha
    for (long i = 0; i < m * n; i++) {
        B[i] *= alpha;
    }
}
