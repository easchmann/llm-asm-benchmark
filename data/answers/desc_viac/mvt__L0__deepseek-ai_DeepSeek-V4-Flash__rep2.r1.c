#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    for (long i = 0; i < n; i++) {
        double acc1 = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            acc1 += row[j] * y_1[j];
        }
        x1[i] += acc1;
    }

    for (long i = 0; i < n; i++) {
        double acc2 = 0.0;
        for (long j = 0; j < n; j++) {
            acc2 += A[j * n + i] * y_2[j];
        }
        x2[i] += acc2;
    }
}
