#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    // Compute tmp = A * x  (size m)
    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *Ai = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    // Initialize y to zero
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    // Compute y = A^T * tmp  (size n)
    for (long i = 0; i < m; ++i) {
        const double *Ai = A + i * n;
        double tmp_i = tmp[i];
        for (long j = 0; j < n; ++j) {
            y[j] += Ai[j] * tmp_i;
        }
    }
}
