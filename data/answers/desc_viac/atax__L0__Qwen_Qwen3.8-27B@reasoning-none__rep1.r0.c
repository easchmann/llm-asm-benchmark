#include <math.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* Initialize y to zero */
    for (long j = 0; j < n; j++) {
        y[j] = 0.0;
    }

    /* For each row i, compute tmp[i] = sum_j A[i][j] * x[j] */
    for (long i = 0; i < m; i++) {
        double tmp_i = 0.0;
        for (long j = 0; j < n; j++) {
            tmp_i += A[i * n + j] * x[j];
        }
        tmp[i] = tmp_i;

        /* Accumulate into y: y[j] += A[i][j] * tmp[i] */
        for (long j = 0; j < n; j++) {
            y[j] += A[i * n + j] * tmp_i;
        }
    }
}
