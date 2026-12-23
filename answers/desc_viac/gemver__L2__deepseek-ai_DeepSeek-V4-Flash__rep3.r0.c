```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    // Step 2: x = x + beta * A^T * y + z
    // We need A^T * y, i.e., for each element of result:
    // (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j*n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    // Step 3: w = w + alpha * A * x
    // Note: x has been updated in step 2, so use the new x.
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
