#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long j = 0; j < n; j++) {
        double t1 = y_1[j];
        double t2 = y_2[j];
        const double *row = A + j * n;
        for (long i = 0; i < n; i++) {
            x1[i] += t1 * row[i];
            x2[i] += t2 * A[i * n + j];
        }
    }
}
