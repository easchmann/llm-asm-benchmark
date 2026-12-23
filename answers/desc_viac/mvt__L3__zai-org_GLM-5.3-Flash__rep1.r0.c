#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j] : row-wise access to A */
    for (i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        double acc = x1[i];
        for (j = 0; j < n; j++) {
            acc += row[j] * y_1[j];
        }
        x1[i] = acc;
    }

    /* x2[j] += sum_i A[i][j] * y_2[i] : column-wise, accumulate directly into x2 */
    for (i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        double y2i = y_2[i];
        for (j = 0; j < n; j++) {
            x2[j] += row[j] * y2i;
        }
    }
}
