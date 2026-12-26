#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Zero the output vector y (n elements) */
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (long i = 0; i < m; ++i) {
        const double *row = A + i * n;

        /* tmp[i] = (A * x)[i] */
        double s = 0.0;
        for (long j = 0; j < n; ++j) {
            s += row[j] * x[j];
        }
        tmp[i] = s;

        /* y += tmp[i] * A[i, :] */
        for (long j = 0; j < n; ++j) {
            y[j] += row[j] * s;
        }
    }
}
