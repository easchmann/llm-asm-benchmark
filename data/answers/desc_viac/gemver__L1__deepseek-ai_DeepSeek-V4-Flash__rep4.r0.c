#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // First loop: update A with outer product combinations
    for (long i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        long base = i * n;
        for (long j = 0; j < n; j++) {
            A[base + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Second loop: x[i] += beta * sum_j A[j][i] * y[j]
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum;
    }

    // Third loop: x[i] += z[i]
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }

    // Fourth loop: w[i] += alpha * sum_j A[i][j] * x[j]
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        long base = i * n;
        for (long j = 0; j < n; j++) {
            sum += A[base + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
