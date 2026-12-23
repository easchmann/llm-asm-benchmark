#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Zero the output vector */
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* tmp[i] = row i of A dot x  (sequential access on A's row) */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)i * n;
        double acc = 0.0;
        for (long j = 0; j < n; j++) {
            acc += row[j] * x[j];
        }
        tmp[i] = acc;
    }

    /* y += tmp[i] * (column i of A), accumulated row by row:
       for each row i, add row[i][j] * tmp[i] into y[j].
       This keeps accesses to A sequential and y read/write per row. */
    for (long i = 0; i < m; i++) {
        const double *row = A + (long)i * n;
        const double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += row[j] * t;
        }
    }
}
