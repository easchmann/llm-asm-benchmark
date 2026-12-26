#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double t = 0.0;
        double s = 0.0;
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        for (long j = 0; j < n; j++) {
            t = Arow[j] * x[j] + t;
            s = Brow[j] * x[j] + s;
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
