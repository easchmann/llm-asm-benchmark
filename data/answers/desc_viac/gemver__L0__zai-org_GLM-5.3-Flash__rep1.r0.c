#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* A = A + u1*v1^T + u2*v2^T */
    for (long i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            row[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x = x * beta * A^T * y  (accumulate over j for each i) */
    for (long i = 0; i < n; i++) {
        double xi = x[i];
        for (long j = 0; j < n; j++) {
            xi += beta * A[j * n + i] * y[j];
        }
        x[i] = xi;
    }

    /* x = x + z */
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* w = w + alpha * A * x */
    for (long i = 0; i < n; i++) {
        double wi = w[i];
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            wi += alpha * row[j] * x[j];
        }
        w[i] = wi;
    }
}
