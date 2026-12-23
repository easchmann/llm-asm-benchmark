#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j] */
    for (i = 0; i < n; i++) {
        double sum = x1[i];
        const double *row = A + i * n;
        for (j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
        }
        x1[i] = sum;
    }

    /* x2[j] += sum_i A[i][j] * y_2[i]   (i.e. A^T * y_2 added to x2) */
    for (i = 0; i < n; i++) {
        double y2i = y_2[i];
        const double *row = A + i * n;
        for (j = 0; j < n; j++) {
            x2[j] += row[j] * y2i;
        }
    }
}
