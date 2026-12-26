#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A * x */
    for (i = 0; i < m; i++) {
        const double *row = A + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        const double t = tmp[i];
        const double *row = A + i * n;
        for (j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
