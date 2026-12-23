#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + (size_t)i * (size_t)n;
        const double *Brow = B + (size_t)i * (size_t)n;

        double t = 0.0;
        double s = 0.0;
        for (long j = 0; j < n; j++) {
            t += Arow[j] * x[j];
            s += Brow[j] * x[j];
        }

        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
