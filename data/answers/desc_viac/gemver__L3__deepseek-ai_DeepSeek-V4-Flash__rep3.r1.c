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

    // Update x = x + beta * A^T * y + z
    // Compute temp = A^T * y
    double temp[8192]; // large enough for typical use; if n > 8192, need heap
    // For safety, use alloca or malloc. We'll use a simple fixed buffer for small n,
    // but for robustness in general we should allocate dynamically.
    // To keep it simple and correct, we'll use malloc from <stdlib.h>.
    // But the requirement says only <math.h>. So we'll use a VLA (C99) or alloca.
    // Here we use a VLA (variable length array) which is C99 but not strictly C11.
    // However, GCC supports it. To be safe, we can use alloca from <alloca.h>,
    // but that's not standard either. Simplest: compute on the fly without temp.
    
    // To avoid temp, we can directly compute x[i] = x[i] + beta * sum_j A[j*n+i]*y[j] + z[i]
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    // Update w = w + alpha * A * x (using updated A and updated x)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
