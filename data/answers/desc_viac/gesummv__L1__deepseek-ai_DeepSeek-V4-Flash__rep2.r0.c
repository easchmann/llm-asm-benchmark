#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; ++i) {
        double sum_a = 0.0;
        double sum_b = 0.0;
        const double *row_a = A + i * n;
        const double *row_b = B + i * n;
        for (long j = 0; j < n; ++j) {
            sum_a += row_a[j] * x[j];
            sum_b += row_b[j] * x[j];
        }
        tmp[i] = sum_a;
        y[i] = alpha * sum_a + beta * sum_b;
    }
}
