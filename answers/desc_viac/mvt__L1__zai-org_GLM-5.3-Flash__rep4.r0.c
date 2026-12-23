#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;
    const long nn = n;

    /* x1[i] += sum_j A[i][j] * y_1[j]
       Row-wise dot products: accesses A row-major sequentially. */
    for (i = 0; i < nn; ++i) {
        double sum = 0.0;
        const double *row = A + (long)i * nn;
        for (j = 0; j < nn; ++j) {
            sum += row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j]
       Original formulation walks down columns of A (bad stride).
       Reordered as: for each row j, scatter A[j][i] * y_2[j] into x2,
       which accesses A row-major sequentially and x2 sequentially,
       with x2 elements living in registers/caches across inner iterations. */
    for (j = 0; j < nn; ++j) {
        const double yj = y_2[j];
        const double *row = A + (long)j * nn;
        for (i = 0; i < nn; ++i) {
            x2[i] += row[i] * yj;
        }
    }
}
