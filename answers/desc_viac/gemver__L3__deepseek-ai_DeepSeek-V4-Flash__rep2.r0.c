```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    long i, j;
    
    // Update A: A += u1 * v1^T + u2 * v2^T
    for (i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (j = 0; j < n; j++) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    // Update x: x = x + beta * A^T * y + z
    // First compute temp = A^T * y (using updated A)
    double *temp = (double *)malloc(n * sizeof(double));
    if (temp == NULL) {
        // Handle allocation failure (this should not happen in typical environments)
        return;
    }
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j*n + i] * y[j];  // transpose access
        }
        temp[i] = sum;
    }
    
    // x = x + beta * temp + z
    for (i = 0; i < n; i++) {
        x[i] = x[i] + beta * temp[i] + z[i];
    }
    
    // Update w: w = w + alpha * A * x (using updated A and updated x)
    // Compute A * x
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
    
    free(temp);
}
