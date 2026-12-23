#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j] */
    /* x2[i] += sum_j A[j][i] * y_2[j] */

    for (i = 0; i < n; i++) {
        double s1 = x1[i];
        double s2 = x2[i];
        const double *row = A + i * n;

        for (j = 0; j < n; j++) {
            s1 += row[j] * y_1[j];
            s2 += A[j * n + i] * y_2[j];
        }

        x1[i] = s1;
        x2[i] = s2;
    }
}
