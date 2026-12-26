#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double tmp_i = 0.0;
        double y_i = 0.0;
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        for (long j = 0; j < n; j++) {
            tmp_i = Arow[j] * x[j] + tmp_i;
            y_i = Brow[j] * x[j] + y_i;
        }
        tmp[i] = tmp_i;
        y[i] = alpha * tmp_i + beta * y_i;
    }
}
