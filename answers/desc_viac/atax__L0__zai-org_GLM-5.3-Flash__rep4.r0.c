#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Zero y (output only; undefined on entry) */
    for (j = 0; j < n; j++)
        y[j] = 0.0;

    for (i = 0; i < m; i++) {
        const double *row = A + (size_t)i * (size_t)n;

        /* tmp[i] = row of A times x */
        double ti = 0.0;
        for (j = 0; j < n; j++)
            ti += row[j] * x[j];
        tmp[i] = ti;

        /* y += tmp[i] * row of A */
        const double t = tmp[i];
        for (j = 0; j < n; j++)
            y[j] += t * row[j];
    }
}
