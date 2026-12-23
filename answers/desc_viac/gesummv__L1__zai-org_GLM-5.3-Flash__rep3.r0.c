#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + (size_t)i * (size_t)n;
        const double *Bi = B + (size_t)i * (size_t)n;
        double sumA = 0.0;
        double sumB = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            sumA += Ai[j] * xj;
            sumB += Bi[j] * xj;
        }
        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
