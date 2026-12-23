#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    /* tmp = x (will accumulate A * x) */
    for (long i = 0; i < n; i++) {
        tmp[i] = 0.0;
    }

    /* Compute tmp = A * x */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Ai = A + (long)((size_t)i * (size_t)n);
        for (long j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Compute y = alpha * tmp + beta * B * x */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Bi = B + (long)((size_t)i * (size_t)n);
        for (long j = 0; j < n; j++) {
            sum += Bi[j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * sum;
    }
}
