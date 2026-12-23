#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* First loop: x1[i] += sum_j A[i*n + j] * y_1[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (j = 0; j < n; j++) {
            sum += A_row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* Second loop: x2[i] += sum_j A[j*n + i] * y_2[j] */
    /* This is the transpose: column i of A dotted with y_2 */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] += sum;
    }
}
