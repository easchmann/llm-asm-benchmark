#include <stddef.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Initialize y to zero */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    for (i = 0; i < m; i++) {
        /* tmp[i] = row i of A dotted with x */
        const double *Ai = A + (long)i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        tmp[i] = s;

        /* Accumulate scaled row into y */
        const double ti = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += Ai[j] * ti;
        }
    }
}
