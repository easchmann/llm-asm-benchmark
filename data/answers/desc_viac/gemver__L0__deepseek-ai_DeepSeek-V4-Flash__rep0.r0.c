#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            A[i * n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }
    
    // Update x using the transposed A (column access)
    // x[i] += beta * sum_j A[j*n+i] * y[j]
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum;
    }
    
    // x[i] += z[i]
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }
    
    // Update w: w[i] += alpha * sum_j A[i*n+j] * x[j]
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
