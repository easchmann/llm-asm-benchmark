#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * (size_t)n;
        const double *Bi = B + (size_t)i * (size_t)n;
        double ta = 0.0;
        double tb = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            ta += Ai[j] * xj;
            tb += Bi[j] * xj;
        }
        tmp[i] = ta;
        y[i] = alpha * ta + beta * tb;
    }
}
