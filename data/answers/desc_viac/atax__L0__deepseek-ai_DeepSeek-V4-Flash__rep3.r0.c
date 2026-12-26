#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    
    // Main computation
    for (long i = 0; i < m; i++) {
        tmp[i] = 0.0;
        // Compute tmp[i] = A[i,*] dot x
        for (long j = 0; j < n; j++) {
            tmp[i] += A[i * n + j] * x[j];
        }
        // Accumulate y[j] += A[i,j] * tmp[i]
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * tmp[i];
        }
    }
}
