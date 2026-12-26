#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            Ai[j] = Ai[j] + u1i * v1[j] + u2i * v2[j];
        }
    }

    /* x = beta * A^T * y + x */
    /* Iterate j in the outer loop so that A is traversed row-major
       (cache friendly); each x[i] still accumulates over j in
       increasing order, matching the reference computation. */
    for (j = 0; j < n; j++) {
        double betayj = beta * y[j];
        const double *Aj = A + j * n;
        for (i = 0; i < n; i++) {
            x[i] = x[i] + betayj * Aj[i];
        }
    }

    /* x = x + z */
    for (i = 0; i < n; i++) {
        x[i] = x[i] + z[i];
    }

    /* w = alpha * A * x + w */
    for (i = 0; i < n; i++) {
        double wi = w[i];
        const double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            wi = wi + alpha * Ai[j] * x[j];
        }
        w[i] = wi;
    }
}
