#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    for (long i = 0; i < n; i++) {
        double sum1 = x1[i];
        double sum2 = x2[i];
        for (long j = 0; j < n; j++) {
            sum1 += A[i * n + j] * y_1[j];
            sum2 += A[j * n + i] * y_2[j];
        }
        x1[i] = sum1;
        x2[i] = sum2;
    }
}
