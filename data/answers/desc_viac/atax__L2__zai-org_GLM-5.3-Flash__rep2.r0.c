#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A * x */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp, accumulated row-wise for good memory access */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        double ti = tmp[i];
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            y[j] += Ai[j] * ti;
        }
    }
}
