#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    
    // Main computation
    for (long i = 0; i < m; i++) {
        tmp[i] = 0.0;
        
        // First loop: compute tmp[i] = A[i][:] * x
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            tmp[i] += row[j] * x[j];
        }
        
        // Second loop: accumulate y[j] += A[i][j] * tmp[i]
        // Here tmp[i] is a scalar, so we multiply each element of the row
        double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
