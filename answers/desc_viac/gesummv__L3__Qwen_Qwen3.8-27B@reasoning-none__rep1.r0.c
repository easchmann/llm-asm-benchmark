#include <math.h>

void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    long i, j;
    
    /* Compute y = alpha * A * x + beta * B * x */
    /* We can do this in two passes or compute tmp = A*x first */
    
    /* First pass: compute tmp = A * x */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }
    
    /* Second pass: compute y[i] = alpha * tmp[i] + beta * (B * x)[i] */
    for (i = 0; i < n; i++) {
        double sum_bx = 0.0;
        for (j = 0; j < n; j++) {
            sum_bx += B[i * n + j] * x[j];
        }
        y[i] = alpha * tmp[i] + beta * sum_bx;
    }
}
