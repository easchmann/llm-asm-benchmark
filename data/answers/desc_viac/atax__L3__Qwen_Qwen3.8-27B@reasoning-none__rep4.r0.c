#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    long i, j, k;
    
    /* Step 1: Compute tmp = A * x
       tmp has m elements.
       tmp[i] = sum over j of A[i*n + j] * x[j]
    */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }
    
    /* Step 2: Compute y = A^T * tmp
       y has n elements.
       y[j] = sum over i of A[i*n + j] * tmp[i]
    */
    for (j = 0; j < n; j++) {
        double sum = 0.0;
        for (i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
