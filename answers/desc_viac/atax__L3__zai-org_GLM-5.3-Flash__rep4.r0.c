#include <stddef.h>

/*
 * atax: y = A^T * (A * x)
 *
 * A is m x n, row-major: A[i*n + j].
 * x has n elements, y has n elements, tmp has m elements.
 *
 * The computation is done in two passes:
 *   1) for each row i:  tmp[i] = sum_j A[i][j] * x[j]
 *   2) for each column j: y[j] = sum_i A[i][j] * tmp[i]
 *
 * Pass 2 is a column-oriented traversal to accumulate directly into y,
 * avoiding the need for extra storage and keeping memory access to
 * sequential writes into y per row of A.
 */
void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Pass 1: tmp = A * x */
    for (i = 0; i < m; ++i) {
        const double *row = A + (long)i * (long)n;
        double s = 0.0;
        for (j = 0; j < n; ++j) {
            s += row[j] * x[j];
        }
        tmp[i] = s;
    }

    /* Pass 2: y = A^T * tmp */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; ++i) {
        const double *row = A + (long)i * (long)n;
        const double t = tmp[i];
        for (j = 0; j < n; ++j) {
            y[j] += row[j] * t;
        }
    }
}
