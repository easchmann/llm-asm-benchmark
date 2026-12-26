#include <stddef.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    for (long i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *Ai = A + i * n;
        for (long j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* x[i] += beta * sum_j A[j][i] * y[j] */
    for (long i = 0; i < n; i++) {
        double acc = 0.0;
        for (long j = 0; j < n; j++) {
            acc += A[j * n + i] * y[j];
        }
        x[i] += beta * acc;
    }

    /* x[i] += z[i] */
    for (long i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* w[i] += alpha * sum_j A[i][j] * x[j] */
    for (long i = 0; i < n; i++) {
        double acc = 0.0;
        const double *Ai = A + i * n;
        for (long j = 0; j < n; j++) {
            acc += Ai[j] * x[j];
        }
        w[i] += alpha * acc;
    }
}
