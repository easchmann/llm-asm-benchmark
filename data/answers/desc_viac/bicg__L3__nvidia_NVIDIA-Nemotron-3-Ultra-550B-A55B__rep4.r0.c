#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize output vectors to zero
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }
    for (long i = 0; i < n; ++i) {
        q[i] = 0.0;
    }

    // Compute s = A^T * r
    for (long i = 0; i < n; ++i) {
        double ri = r[i];
        if (ri == 0.0) continue;
        const double *Ai = A + i * m;
        for (long j = 0; j < m; ++j) {
            s[j] += Ai[j] * ri;
        }
    }

    // Compute q = A * p
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *Ai = A + i * m;
        for (long j = 0; j < m; ++j) {
            sum += Ai[j] * p[j];
        }
        q[i] = sum;
    }
}
