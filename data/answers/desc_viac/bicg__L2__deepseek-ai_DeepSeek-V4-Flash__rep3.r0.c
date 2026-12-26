```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize outputs to zero
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
    }

    // Compute s = A^T * r  (s[i] = sum_j A[j*m + i] * r[j])
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * m + i] * r[j];
        }
        s[i] = sum;
    }

    // Compute q = A * p  (q[i] = sum_j A[i*m + j] * p[j])
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
