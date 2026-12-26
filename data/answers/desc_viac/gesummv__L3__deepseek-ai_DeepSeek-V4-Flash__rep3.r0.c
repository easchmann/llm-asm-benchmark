#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    // Compute tmp = A * x
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *row_A = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += row_A[j] * x[j];
        }
        tmp[i] = sum;
    }

    // Compute y = alpha * tmp + beta * (B * x)
    // We can compute B*x directly into y and then combine
    for (long i = 0; i < n; i++) {
        double b_sum = 0.0;
        const double *row_B = B + i * n;
        for (long j = 0; j < n; j++) {
            b_sum += row_B[j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * b_sum;
    }
}
