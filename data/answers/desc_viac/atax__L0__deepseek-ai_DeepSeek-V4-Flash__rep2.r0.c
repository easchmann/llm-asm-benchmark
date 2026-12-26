#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    
    // Compute tmp and accumulate into y
    for (long i = 0; i < m; i++) {
        tmp[i] = 0.0;
        // Compute dot product of row i with x
        for (long j = 0; j < n; j++) {
            tmp[i] += A[i * n + j] * x[j];
        }
        // Accumulate outer product contribution to y
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * tmp[i];
        }
    }
}
