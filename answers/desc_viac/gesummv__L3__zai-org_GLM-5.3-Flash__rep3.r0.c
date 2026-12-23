#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    long i, j;

    /* tmp[i] = alpha * (A x)_i */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        const double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            s += Ai[j] * x[j];
        }
        tmp[i] = alpha * s;
    }

    /* y = tmp + beta * (B x) */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        const double *Bi = B + i * n;
        for (j = 0; j < n; j++) {
            s += Bi[j] * x[j];
        }
        y[i] = tmp[i] + beta * s;
    }
}
