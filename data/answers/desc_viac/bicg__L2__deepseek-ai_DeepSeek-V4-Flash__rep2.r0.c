```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize output vectors to zero (they are output only, so we can write directly)
    for (long i = 0; i < m; i++) {
        s[i] = 0.0;
    }
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
    }

    // Compute q = A * p  (n x m matrix times m-vector -> n-vector)
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }

    // Compute s = A^T * r  (m x n matrix times n-vector -> m-vector)
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * m + i] * r[j];
        }
        s[i] = sum;
    }
}
