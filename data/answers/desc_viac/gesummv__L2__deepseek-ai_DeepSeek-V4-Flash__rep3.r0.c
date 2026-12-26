#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B,
             double *tmp, const double *x, double *y) {
    // Compute tmp = A * x
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }

    // Compute y = alpha * (A*x) + beta * (B*x)
    for (long i = 0; i < n; i++) {
        double bsum = 0.0;
        for (long j = 0; j < n; j++) {
            bsum += B[i * n + j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * bsum;
    }
}
