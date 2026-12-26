#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Zero the output vector y (length n). */
    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    /* tmp[i] = row_i(A) . x */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)(i * n);
        double sum = 0.0;
        for (long j = 0; j < n; j++)
            sum += row[j] * x[j];
        tmp[i] = sum;
    }

    /* y += tmp[i] * row_i(A) for each row i. */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)(i * n);
        const double t = tmp[i];
        if (t == 0.0)
            continue; /* row contributes nothing */
        for (long j = 0; j < n; j++)
            y[j] += row[j] * t;
    }
}
