#include <stddef.h>

void atax(long m, long n,
          const double * restrict A,
          const double * restrict x,
          double * restrict y,
          double * restrict tmp)
{
    long i, j;

    /* Pass 1: tmp = A x  (row-major friendly: dot product of each row with x) */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        const double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Pass 2: y = A^T tmp  (accumulate column-wise over rows) */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        double t = tmp[i];
        const double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            y[j] += t * row[j];
        }
    }
}
