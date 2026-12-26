#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A * x  (tmp has m elements) */
    for (i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; ++j) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp  (y has n elements; initial contents undefined) */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; ++i) {
        double t = tmp[i];
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; ++j) {
            y[j] += Ai[j] * t;
        }
    }
}
