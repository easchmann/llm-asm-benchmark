#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    for (long j = 0; j < m; j++) {
        s[j] = 0.0;
    }
    for (long i = 0; i < n; i++) {
        q[i] = 0.0;
    }

    for (long i = 0; i < n; i++) {
        for (long j = 0; j < m; j++) {
            s[j] += A[i * m + j] * r[i];
        }
    }

    for (long i = 0; i < n; i++) {
        for (long j = 0; j < m; j++) {
            q[i] += A[i * m + j] * p[j];
        }
    }
}
