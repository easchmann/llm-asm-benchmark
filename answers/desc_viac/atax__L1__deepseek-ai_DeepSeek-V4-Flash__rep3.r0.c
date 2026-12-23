#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    
    // Process each row
    for (long i = 0; i < m; i++) {
        // Compute tmp[i] = sum_j A[i][j] * x[j]
        const double *row = A + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
        
        // Update y[j] += A[i][j] * tmp[i] for all j
        double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
