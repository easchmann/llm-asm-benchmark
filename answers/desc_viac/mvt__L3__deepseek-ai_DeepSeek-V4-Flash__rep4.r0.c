#include <math.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    for (long i = 0; i < n; i++) {
        double sum1 = 0.0;
        double sum2 = 0.0;
        for (long j = 0; j < n; j++) {
            // x1[i] += A[i][j] * y_1[j]
            sum1 += A[i * n + j] * y_1[j];
            // x2[i] += A[j][i] * y_2[j]  (transpose)
            sum2 += A[j * n + i] * y_2[j];
        }
        x1[i] += sum1;
        x2[i] += sum2;
    }
}
