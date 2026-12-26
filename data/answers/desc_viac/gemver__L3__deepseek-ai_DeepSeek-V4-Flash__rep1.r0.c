```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Update A += u1 * v1^T + u2 * v2^T
    for (long i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (long j = 0; j < n; j++) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Compute x = beta * A^T * y + x + z
    // First, compute temp = A^T * y
    double *temp = (double*)malloc(n * sizeof(double));
    if (temp == NULL) return; // allocation failure, but requirement says no other libs, so just return
    for (long j = 0; j < n; j++) {
        double sum = 0.0;
        for (long i = 0; i < n; i++) {
            sum += A[i*n + j] * y[i];
        }
        temp[j] = sum;
    }
    for (long j = 0; j < n; j++) {
        x[j] = beta * temp[j] + x[j] + z[j];
    }

    // Compute w = alpha * A * x + w
    // Reuse temp for A * x
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        temp[i] = sum;
    }
    for (long i = 0; i < n; i++) {
        w[i] += alpha * temp[i];
    }

    free(temp);
}
