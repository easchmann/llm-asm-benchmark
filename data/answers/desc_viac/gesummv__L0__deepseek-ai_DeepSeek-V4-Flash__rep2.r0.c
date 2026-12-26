#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double tmp_sum = 0.0;
        double y_sum = 0.0;
        const double *A_row = A + i * n;
        const double *B_row = B + i * n;
        for (long j = 0; j < n; j++) {
            tmp_sum += A_row[j] * x[j];
            y_sum += B_row[j] * x[j];
        }
        tmp[i] = tmp_sum;
        y[i] = alpha * tmp_sum + beta * y_sum;
    }
}
