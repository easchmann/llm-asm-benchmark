#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    for (long j = 0; j < m; ++j) {
        double acc = 0.0;
        for (long i = 0; i < n; ++i) {
            acc += A[i * m + j] * r[i];
        }
        s[j] = acc;
    }
    
    for (long i = 0; i < n; ++i) {
        double acc = 0.0;
        for (long j = 0; j < m; ++j) {
            acc += A[i * m + j] * p[j];
        }
        q[i] = acc;
    }
}
