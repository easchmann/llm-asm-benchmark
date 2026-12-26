#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1[i] += sum_j A[i][j] * y_1[j]  -- row-major, sequential access */
    for (long i = 0; i < n; i++) {
        const double *row = A + (long)i * n;
        double sum = x1[i];
        for (long j = 0; j < n; j++)
            sum = sum + row[j] * y_1[j];
        x1[i] = sum;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j]  -- A[j][i] strides by n elements */
    for (long i = 0; i < n; i++) {
        const double *col = A + i;
        double sum = x2[i];
        for (long j = 0; j < n; j++)
            sum = sum + col[j * n] * y_2[j];
        x2[i] = sum;
    }
}
