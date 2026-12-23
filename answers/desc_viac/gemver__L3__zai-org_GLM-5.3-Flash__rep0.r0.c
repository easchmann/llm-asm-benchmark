#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A <- A + u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Ai[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* x <- x + beta * A^T * y + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }
    for (j = 0; j < n; j++) {
        double yj = beta * y[j];
        const double *Aj = A + (size_t)j * (size_t)n;
        if (yj != 0.0) {
            for (i = 0; i < n; i++) {
                x[i] += yj * Aj[i];
            }
        }
    }

    /* w <- w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * (size_t)n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
