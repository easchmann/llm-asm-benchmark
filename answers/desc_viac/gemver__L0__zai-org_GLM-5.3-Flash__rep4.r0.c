#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1' + u2*v2' */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            row[j] = row[j] + a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x = x + beta * A' * y */
    for (i = 0; i < n; i++) {
        double xi = x[i];
        for (j = 0; j < n; j++) {
            xi += beta * A[(size_t)j * (size_t)n + i] * y[j];
        }
        x[i] = xi;
    }

    /* x = x + z */
    for (i = 0; i < n; i++) {
        x[i] = x[i] + z[i];
    }

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        double wi = w[i];
        const double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            wi += alpha * row[j] * x[j];
        }
        w[i] = wi;
    }
}
