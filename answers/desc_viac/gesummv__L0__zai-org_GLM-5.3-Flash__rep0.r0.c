#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + (long)i * n;
        const double *Brow = B + (long)i * n;

        double tmp_i = 0.0;
        double y_i = 0.0;

        for (long j = 0; j < n; j++) {
            tmp_i += Arow[j] * x[j];
            y_i += Brow[j] * x[j];
        }

        tmp[i] = tmp_i;
        y[i] = alpha * tmp_i + beta * y_i;
    }
}
