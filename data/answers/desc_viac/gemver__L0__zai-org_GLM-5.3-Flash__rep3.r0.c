#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1' + u2*v2' */
    for (i = 0; i < n; i++) {
        const double a1 = u1[i];
        const double a2 = u2[i];
        double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x = x + beta * A' * y
       The loops are reordered so that A is traversed row-major;
       for each i, the terms are still accumulated in order j = 0..n-1,
       so the result is identical to the original nest. */
    for (j = 0; j < n; j++) {
        const double by = beta * y[j];
        const double *Aj = A + j * n;
        for (i = 0; i < n; i++) {
            x[i] += by * Aj[i];
        }
    }

    /* x = x + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double sum = w[i];
        for (j = 0; j < n; j++) {
            sum += alpha * Ai[j] * x[j];
        }
        w[i] = sum;
    }
}
