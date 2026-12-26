#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        double sum1 = x1[i];
        double sum2 = x2[i];
        const double *row = A + i * n;

        /* x1[i] += sum_j A[i][j] * y_1[j]  (row-wise, cache friendly) */
        for (long j = 0; j < n; j++) {
            sum1 += row[j] * y_1[j];
        }

        /* x2[i] += sum_j A[j][i] * y_2[j]  (column access of A) */
        for (long j = 0; j < n; j++) {
            sum2 += A[j * n + i] * y_2[j];
        }

        x1[i] = sum1;
        x2[i] = sum2;
    }
}
