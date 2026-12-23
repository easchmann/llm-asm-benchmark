#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    // Main computation
    for (long i = 0; i < m; i++) {
        // Compute tmp[i] = A[i, :] * x
        double acc = 0.0;
        for (long j = 0; j < n; j++) {
            acc += A[i * n + j] * x[j];
        }
        tmp[i] = acc;

        // Update y[j] += A[i, j] * tmp[i]
        double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * t;
        }
    }
}
