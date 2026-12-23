#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;
    for (i = 0; i < n; i++) {
        double sum1 = 0.0;
        double sum2 = 0.0;
        const double *row_i = A + i * n;
        for (j = 0; j < n; j++) {
            sum1 += row_i[j] * y_1[j];
            sum2 += A[j * n + i] * y_2[j];
        }
        x1[i] += sum1;
        x2[i] += sum2;
    }
}
