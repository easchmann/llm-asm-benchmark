```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Compute s = A^T * r (r is length n, s is length m)
    for (long j = 0; j < m; ++j) {
        double acc = 0.0;
        for (long i = 0; i < n; ++i) {
            acc += A[i * m + j] * r[i];
        }
        s[j] = acc;
    }
    
    // Compute q = A * p (p is length m, q is length n)
    for (long i = 0; i < n; ++i) {
        double acc = 0.0;
        for (long j = 0; j < m; ++j) {
            acc += A[i * m + j] * p[j];
        }
        q[i] = acc;
    }
}
