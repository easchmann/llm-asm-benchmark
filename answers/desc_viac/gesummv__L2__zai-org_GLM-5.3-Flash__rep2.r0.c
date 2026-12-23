#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    long i, j;

    /* tmp = A x */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Ai = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = alpha * tmp + beta * B x */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Bi = B + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += Bi[j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * sum;
    }
}
