#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    long i, j;
    for (i = 0; i < n; i++) {
        double sum_a = 0.0;
        double sum_b = 0.0;
        for (j = 0; j < n; j++) {
            sum_a += A[i * n + j] * x[j];
            sum_b += B[i * n + j] * x[j];
        }
        tmp[i] = sum_a;
        y[i] = alpha * sum_a + beta * sum_b;
    }
}
