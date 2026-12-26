#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Compute s = A^T * r, where A is n x m, r is length n, s is length m
    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * m + i] * r[j];
        }
        s[i] = sum;
    }
    
    // Compute q = A * p, where A is n x m, p is length m, q is length n
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < m; j++) {
            sum += A[i * m + j] * p[j];
        }
        q[i] = sum;
    }
}
