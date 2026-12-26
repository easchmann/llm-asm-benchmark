#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j, k;

    /* First: compute tmp = A * x
       tmp[i] = sum_j A[i*n + j] * x[j], for i in [0, m)
    */
    for (i = 0; i < m; i++) {
        double sum = 0.0;
        const double *Arow = A + i * n;
        for (j = 0; j < n; j++) {
            sum += Arow[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Second: compute y = A^T * tmp
       y[j] = sum_i A[i*n + j] * tmp[i], for j in [0, n)
    */
    for (j = 0; j < n; j++) {
        double sum = 0.0;
        for (i = 0; i < m; i++) {
            sum += A[i * n + j] * tmp[i];
        }
        y[j] = sum;
    }
}
