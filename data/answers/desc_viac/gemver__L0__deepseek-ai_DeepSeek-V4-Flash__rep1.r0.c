#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // First loop: update A
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) {
            A[i * n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }
    
    // Second loop: update x (using transposed access to A)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += beta * A[j * n + i] * y[j];
        }
        x[i] += sum;
    }
    
    // Third loop: add z to x
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }
    
    // Fourth loop: update w
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += alpha * A[i * n + j] * x[j];
        }
        w[i] += sum;
    }
}
