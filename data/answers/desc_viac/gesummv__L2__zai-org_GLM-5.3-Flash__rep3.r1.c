#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    /* Compute tmp = A * x */
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Compute y = alpha * tmp + beta * B * x */
    for (long i = 0; i < n; i++) {
        const double *Bi = B + i * n;
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += Bi[j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * sum;
    }
}
