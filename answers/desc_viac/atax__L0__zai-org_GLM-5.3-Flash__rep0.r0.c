#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Zero y (output only, undefined initial contents). */
    for (long j = 0; j < n; j++)
        y[j] = 0.0;

    /* First pass: tmp[i] = row i of A dotted with x. */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)((unsigned long)i * (unsigned long)n);
        double acc = 0.0;
        for (long j = 0; j < n; j++)
            acc += row[j] * x[j];
        tmp[i] = acc;
    }

    /* Second pass: y += tmp[i] * (column j of A, accumulated over i). */
    for (long i = 0; i < m; i++) {
        const double ti = tmp[i];
        const double *row = A + (long)((unsigned long)i * (unsigned long)n);
        if (ti == 0.0)
            continue;
        for (long j = 0; j < n; j++)
            y[j] += row[j] * ti;
    }
}
