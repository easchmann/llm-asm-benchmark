/* call-id: 638951 */
#include <math.h>

/*
 * atax: y = A^T A x
 *
 * A is m x n row-major, x has n elements, y has n elements,
 * tmp has m elements and is used as scratch space.
 */
void atax(long m, long n, const double *A, const double *x,
          double *y, double *tmp)
{
    long i, j;

    /* y is output only: initialize it. */
    for (j = 0; j < n; j++)
        y[j] = 0.0;

    for (i = 0; i < m; i++) {
        const double *row = A + i * n;

        /* tmp[i] = sum_j A[i][j] * x[j] */
        double s = 0.0;
        for (j = 0; j < n; j++)
            s += row[j] * x[j];
        tmp[i] = s;

        /* y += tmp[i] * (row i of A) */
        double t = s;
        for (j = 0; j < n; j++)
            y[j] += row[j] * t;
    }
}
