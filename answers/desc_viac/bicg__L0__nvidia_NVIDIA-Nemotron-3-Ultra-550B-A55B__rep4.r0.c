#include <stddef.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    /* Initialize output arrays to zero */
    for (long i = 0; i < m; ++i) {
        s[i] = 0.0;
    }
    for (long i = 0; i < n; ++i) {
        q[i] = 0.0;
    }

    /* Main computation */
    for (long i = 0; i < n; ++i) {
        double r_i = r[i];
        for (long j = 0; j < m; ++j) {
            double a_ij = A[i * m + j];
            s[j] += r_i * a_ij;
            q[i] += a_ij * p[j];
        }
    }
}
