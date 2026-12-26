#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A = A + u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            row[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* Step 2: x = x + beta * A^T * y + z
       Iterate over rows of A (i.e., columns of A^T) so that A is
       accessed contiguously, scattering beta * A[i][j] * y[i] into x[j]. */
    for (i = 0; i < n; i++) {
        double yi = beta * y[i];
        const double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            x[j] += yi * row[j];
        }
    }

    /* x = x + z (must come after the scatter accumulation above) */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 3: w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        double wi = w[i];
        const double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            wi += alpha * row[j] * x[j];
        }
        w[i] = wi;
    }
}
