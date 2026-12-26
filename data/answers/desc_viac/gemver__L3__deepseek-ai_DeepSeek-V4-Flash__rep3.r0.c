#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A = A + u1 * v1^T + u2 * v2^T
    for (long i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (long j = 0; j < n; j++) {
            A[i * n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Compute x = beta * A^T * y + z  (using updated A)
    // First compute temp = A^T * y (store in a temporary vector)
    double *temp = (double *)__builtin_alloca(n * sizeof(double));
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];  // A^T[i,j] = A[j,i]
        }
        temp[i] = sum;
    }

    // Update x = beta * temp + z
    for (long i = 0; i < n; i++) {
        x[i] = beta * temp[i] + z[i];
    }

    // Compute w = alpha * A * x (using updated A and updated x)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = alpha * sum;
    }
}
