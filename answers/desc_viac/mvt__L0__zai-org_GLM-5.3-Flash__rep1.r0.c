#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1[i] += row i of A dot y_1 */
    for (long i = 0; i < n; i++) {
        const double *row = A + (long)i * n;
        double sum = x1[i];
        for (long j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
        }
        x1[i] = sum;
    }

    /* x2[i] += column i of A dot y_2 */
    for (long i = 0; i < n; i++) {
        double sum = x2[i];
        for (long j = 0; j < n; j++) {
            sum += A[(long)j * n + i] * y_2[j];
        }
        x2[i] = sum;
    }
}
