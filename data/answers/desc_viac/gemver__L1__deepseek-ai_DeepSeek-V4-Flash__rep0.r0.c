#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    for (long i = 0; i < n; ++i) {
        const double u1_i = u1[i];
        const double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    // First update of x: x[i] += beta * sum_j A[j][i] * y[j]
    // Need to compute column sums using current A
    // Since A is updated already, use the updated A for this step
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j*n + i] * y[j];
        }
        x[i] += beta * sum;
    }
    
    // Add z to x
    for (long i = 0; i < n; ++i) {
        x[i] += z[i];
    }
    
    // Update w: w[i] += alpha * sum_j A[i][j] * x[j]
    // Use the updated x from previous steps
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
