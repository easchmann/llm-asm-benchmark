#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A x  (row-major access, sequential over j for each row i) */
    for (i = 0; i < m; i++) {
        const double *row = A + (long)i * n;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += row[j] * x[j];
        }
        tmp[i] = s;
    }

    /* y = A^T tmp  (accumulate rows into y so memory access stays
       sequential over j; y starts undefined so zero it first) */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        const double *row = A + (long)i * n;
        const double t = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
