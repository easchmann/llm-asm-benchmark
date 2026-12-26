```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    for (long i = 0; i < n; ++i) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    // Step 2: Compute A^T * y (temporary) and update x = x + beta * A^T * y + z
    // We need A^T * y: (A^T * y)_i = sum_j A[j*n + i] * y[j]
    double* temp = (double*)malloc(n * sizeof(double));
    if (!temp) return; // Should not fail, but guard for completeness
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j*n + i] * y[j];
        }
        temp[i] = sum;
    }
    
    // Update x
    for (long i = 0; i < n; ++i) {
        x[i] = x[i] + beta * temp[i] + z[i];
    }
    free(temp);
    
    // Step 3: Compute A * x (using updated x) and update w = w + alpha * A * x
    // A * x: (A*x)_i = sum_j A[i*n + j] * x[j]
    double* temp2 = (double*)malloc(n * sizeof(double));
    if (!temp2) return;
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        temp2[i] = sum;
    }
    
    // Update w
    for (long i = 0; i < n; ++i) {
        w[i] += alpha * temp2[i];
    }
    free(temp2);
}
