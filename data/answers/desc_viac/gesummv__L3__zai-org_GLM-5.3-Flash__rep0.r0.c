#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    long i, j;

    /* tmp = A * x */
    for (i = 0; i < n; i++) {
        double acc = 0.0;
        const double *Arow = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            acc += Arow[j] * x[j];
        }
        tmp[i] = alpha * acc;
    }

    /* y = beta * B * x + tmp */
    for (i = 0; i < n; i++) {
        double acc = 0.0;
        const double *Brow = B + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            acc += Brow[j] * x[j];
        }
        y[i] = tmp[i] + beta * acc;
    }
}
