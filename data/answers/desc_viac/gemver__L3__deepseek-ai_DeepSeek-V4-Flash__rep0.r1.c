#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // First update A: A = A + u1*v1^T + u2*v2^T
    for (long i = 0; i < n; ++i) {
        const double u1_i = u1[i];
        const double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Update x: x = x + beta * A^T * y + z
    // Compute A^T * y into a temporary array (using updated A)
    double temp[n];
    for (long j = 0; j < n; ++j) {
        double sum = 0.0;
        for (long i = 0; i < n; ++i) {
            sum += A[i*n + j] * y[i];
        }
        temp[j] = sum;
    }
    for (long i = 0; i < n; ++i) {
        x[i] += beta * temp[i] + z[i];
    }

    // Update w: w = w + alpha * A * x_new (where x_new is updated x)
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
