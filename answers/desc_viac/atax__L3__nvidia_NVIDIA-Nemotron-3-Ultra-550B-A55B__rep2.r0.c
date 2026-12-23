#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    long i, j;

    // Compute tmp = A * x
    for (i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    // Compute y = A^T * tmp
    for (j = 0; j < n; ++j) {
        double sum = 0.0;
        for (i = 0; i < m; ++i) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
