#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;
    const double *row;

    /* x1[i] += sum_j A[i][j] * y_1[j]
       Row-major traversal of A: contiguous access along j. */
    for (i = 0; i < n; i++) {
        double acc = x1[i];
        row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            acc += row[j] * y_1[j];
        }
        x1[i] = acc;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j]
       Instead of striding down columns of A, reorganize as:
       for each j: x2[i] += A[j][i] * y_2[j] for all i,
       which keeps both A's row and x2 contiguous in the inner loop. */
    for (j = 0; j < n; j++) {
        double yj = y_2[j];
        if (yj == 0.0)
            continue;
        row = A + (size_t)j * (size_t)n;
        for (i = 0; i < n; i++) {
            x2[i] += row[i] * yj;
        }
    }
}
