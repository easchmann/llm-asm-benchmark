#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    
    // Compute tmp[i] = A[i][:] dot x[:] for each row i
    for (long i = 0; i < m; i++) {
        tmp[i] = 0.0;
        long base = i * n;
        for (long j = 0; j < n; j++) {
            tmp[i] += A[base + j] * x[j];
        }
    }
    
    // Accumulate into y: y[j] += A[i][j] * tmp[i] for all i,j
    for (long i = 0; i < m; i++) {
        long base = i * n;
        double ti = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += A[base + j] * ti;
        }
    }
}
