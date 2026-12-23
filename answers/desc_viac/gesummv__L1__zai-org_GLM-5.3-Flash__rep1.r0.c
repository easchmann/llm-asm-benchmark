#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * n;
        const double *Bi = B + (size_t)i * n;
        double t = 0.0;
        double s = 0.0;
        for (j = 0; j < n; j++) {
            double xj = x[j];
            t += Ai[j] * xj;
            s += Bi[j] * xj;
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
