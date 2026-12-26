#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double ti = 0.0;
        double yi = 0.0;
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;

        for (long j = 0; j < n; j++) {
            double xj = x[j];
            ti = Ai[j] * xj + ti;
            yi = Bi[j] * xj + yi;
        }

        tmp[i] = ti;
        y[i] = alpha * ti + beta * yi;
    }
}
