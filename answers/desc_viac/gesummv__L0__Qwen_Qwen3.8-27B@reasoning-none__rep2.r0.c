#include <stddef.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double tmp_val = 0.0;
        double y_val = 0.0;
        long offset = i * n;
        for (long j = 0; j < n; j++) {
            tmp_val = A[offset + j] * x[j] + tmp_val;
            y_val = B[offset + j] * x[j] + y_val;
        }
        tmp[i] = tmp_val;
        y[i] = alpha * tmp_val + beta * y_val;
    }
}
