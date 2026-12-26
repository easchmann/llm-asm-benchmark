```c
#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Compute tmp[i] = (A * x)[i] for i = 0 .. m-1
    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }
    
    // Compute y[j] = (A^T * tmp)[j] for j = 0 .. n-1
    for (long j = 0; j < n; ++j) {
        double sum = 0.0;
        for (long i = 0; i < m; ++i) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
