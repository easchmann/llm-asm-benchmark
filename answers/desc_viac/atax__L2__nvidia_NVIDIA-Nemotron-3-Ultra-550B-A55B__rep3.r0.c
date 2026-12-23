#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Compute tmp = A * x */
    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *Ai = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Compute y = A^T * tmp, initialize y to zero first */
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (long i = 0; i < m; ++i) {
        double t = tmp[i];
        const double *Ai = A + i * n;
        for (long j = 0; j < n; ++j) {
            y[j] += Ai[j] * t;
        }
    }
}
