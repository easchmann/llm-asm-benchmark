#include <stdint.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* Step 2: x = beta * A^T y + z  (accumulated into existing x) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[(size_t)j * (size_t)n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    /* Step 3: w = alpha * A x  (accumulated into existing w) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
