```c
#include <math.h>

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) {
    // Initialize outputs to zero (since they are output-only and initial contents undefined)
    for (long j = 0; j < m; ++j) {
        s[j] = 0.0;
    }
    for (long i = 0; i < n; ++i) {
        q[i] = 0.0;
    }

    // Compute s = A^T * r: s[j] = sum_i A[i*m + j] * r[i]
    for (long i = 0; i < n; ++i) {
        double r_i = r[i];
        const double *row = A + i * m;
        for (long j = 0; j < m; ++j) {
            s[j] += row[j] * r_i;
        }
    }

    // Compute q = A * p: q[i] = sum_j A[i*m + j] * p[j]
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * m;
        double sum = 0.0;
        for (long j = 0; j < m; ++j) {
            sum += row[j] * p[j];
        }
        q[i] = sum;
    }
}
