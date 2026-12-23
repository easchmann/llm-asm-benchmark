#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;
    
    // First loop: update A
    for (i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        long row = i * n;
        for (j = 0; j < n; j++) {
            A[row + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    // Second loop: update x with beta * A^T * y
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum;
    }
    
    // Third loop: add z to x
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }
    
    // Fourth loop: update w with alpha * A * x
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        long row = i * n;
        for (j = 0; j < n; j++) {
            sum += A[row + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
