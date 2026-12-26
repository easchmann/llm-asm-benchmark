#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A <- A + u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x <- x + beta * A^T * y  (x[i] += beta * sum_j A[j][i] * y[j]) */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        for (j = 0; j < n; j++) {
            s += A[(size_t)j * (size_t)n + (size_t)i] * y[j];
        }
        x[i] += beta * s;
    }

    /* x <- x + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* w <- w + alpha * A * x  (w[i] += alpha * sum_j A[i][j] * x[j]) */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        w[i] += alpha * s;
    }
}
