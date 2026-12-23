#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double sum_tmp = 0.0;
        double sum_y = 0.0;
        for (long j = 0; j < n; j++) {
            sum_tmp += A[i * n + j] * x[j];
            sum_y += B[i * n + j] * x[j];
        }
        tmp[i] = sum_tmp;
        y[i] = alpha * sum_tmp + beta * sum_y;
    }
}
