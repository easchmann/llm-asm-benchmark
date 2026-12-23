#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    for (long i = 0; i < n; ++i) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Update x: x[i] += beta * sum_j A[j][i] * y[j] + z[i]
    // First compute the sum into temporary, then add to x after loop to avoid using modified A in the same step
    double* temp = (double*)malloc(n * sizeof(double));
    if (temp == NULL) return; // if allocation fails, do nothing (but should not happen in normal use)
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j*n + i] * y[j];
        }
        temp[i] = beta * sum;
    }
    for (long i = 0; i < n; ++i) {
        x[i] += temp[i] + z[i];
    }
    free(temp);

    // Update w: w[i] += alpha * sum_j A[i][j] * x[j]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
