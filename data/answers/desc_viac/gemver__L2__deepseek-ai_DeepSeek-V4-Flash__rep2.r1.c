#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    long i, j;
    
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    for (i = 0; i < n; i++) {
        for (j = 0; j < n; j++) {
            A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }
    
    // Step 2: x = x + beta * A^T * y + z
    // We need to compute A^T * y. Since A is stored row-major, 
    // element (i,j) is A[i*n+j], so (A^T*y)_i = sum_j A[j*n+i] * y[j]
    // We'll compute into a temporary VLA (supported by GCC as an extension)
    {
        double temp[n]; // VLA - GCC supports it. C11 optional but commonly available.
        for (i = 0; i < n; i++) {
            double sum = 0.0;
            for (j = 0; j < n; j++) {
                sum += A[j*n + i] * y[j]; // A^T (i,j) = A(j,i)
            }
            temp[i] = sum;
        }
        for (i = 0; i < n; i++) {
            x[i] = x[i] + beta * temp[i] + z[i];
        }
    }
    
    // Step 3: w = w + alpha * A * x
    // Here A is the updated A, and x is the updated x from step 2.
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
