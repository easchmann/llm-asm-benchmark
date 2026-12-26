#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Ai[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* Step 2: x = beta * A^T y + x */
    for (i = 0; i < n; i++) {
        double xi = x[i];
        for (j = 0; j < n; j++) {
            xi += beta * A[(size_t)j * (size_t)n + i] * y[j];
        }
        x[i] = xi;
    }

    /* Step 3: x = x + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 4: w = alpha * A x + w */
    for (i = 0; i < n; i++) {
        double wi = w[i];
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            wi += alpha * Ai[j] * x[j];
        }
        w[i] = wi;
    }
}
