#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    /* Compute tmp = A * x */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += A_row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Compute y = alpha * tmp + beta * (B * x) */
    for (long i = 0; i < n; i++) {
        double bx = 0.0;
        const double *B_row = B + i * n;
        for (long j = 0; j < n; j++) {
            bx += B_row[j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * bx;
    }
}
