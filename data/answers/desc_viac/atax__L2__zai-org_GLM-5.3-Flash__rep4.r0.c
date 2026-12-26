#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A x  (m elements) */
    for (i = 0; i < m; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += row[j] * x[j];
        }
        tmp[i] = s;
    }

    /* y = A^T tmp  (n elements) */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        const double t = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += t * row[j];
        }
    }
}
