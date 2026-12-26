#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    /*
     * Compute y = A^T * (A * x)
     * Step 1: tmp = A * x  (tmp has m elements)
     *   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
     * Step 2: y = A^T * tmp  (y has n elements)
     *   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
     */
    
    /* Step 1: tmp = A * x */
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += A_row[j] * x[j];
        }
        tmp[i] = sum;
    }
    
    /* Step 2: y = A^T * tmp */
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
