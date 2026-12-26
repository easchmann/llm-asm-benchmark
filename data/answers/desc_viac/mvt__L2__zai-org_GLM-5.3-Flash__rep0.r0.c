#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1 = x1 + A*y_1 */
    for (long i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        double sum = x1[i];
        for (long j = 0; j < n; j++) {
            sum += row[j] * y_1[j];
        }
        x1[i] = sum;
    }

    /* x2 = x2 + A^T*y_2, accumulated in row-major order for cache friendliness */
    for (long j = 0; j < n; j++) {
        x2[j] += 0.0;
    }
    for (long i = 0; i < n; i++) {
        const double yi = y_2[i];
        const double *row = A + (size_t)i * (size_t)n;
        for (long j = 0; j < n; j++) {
            x2[j] += row[j] * yi;
        }
    }
}
