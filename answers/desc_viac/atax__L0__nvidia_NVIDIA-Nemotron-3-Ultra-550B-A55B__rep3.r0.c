#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    for (long i = 0; i < m; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * sum;
        }
    }
}
