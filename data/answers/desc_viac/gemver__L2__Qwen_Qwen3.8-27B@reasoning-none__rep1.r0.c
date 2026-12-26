#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;
    
    /* Step 1: A = A + u1 v1^T + u2 v2^T */
    for (i = 0; i < n; i++) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (j = 0; j < n; j++) {
            A[i * n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    /* Step 2: x = x + beta A^T y + z */
    /* A^T y: result[i] = sum_j A[j][i] * y[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }
    
    /* Step 3: w = w + alpha A x */
    /* A x: result[i] = sum_j A[i][j] * x[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
