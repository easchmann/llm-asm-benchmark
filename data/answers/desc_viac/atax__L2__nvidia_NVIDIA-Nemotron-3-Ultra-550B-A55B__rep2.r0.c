#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Compute tmp = A * x
    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    // Initialize y to zero
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    // Compute y = A^T * tmp
    for (long i = 0; i < m; ++i) {
        const double *row = A + i * n;
        double tmp_i = tmp[i];
        for (long j = 0; j < n; ++j) {
            y[j] += row[j] * tmp_i;
        }
    }
}
