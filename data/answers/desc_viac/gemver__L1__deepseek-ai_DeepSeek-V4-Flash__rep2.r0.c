#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    // Update A: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    for (i = 0; i < n; ++i) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        double *A_row = A + i * n;
        for (j = 0; j < n; ++j) {
            A_row[j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Update x: x[i] += beta * sum_j A[j][i] * y[j] + z[i]
    // Note: we compute the sum first and then apply to all x
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        for (j = 0; j < n; ++j) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum + z[i];
    }

    // Update w: w[i] += alpha * sum_j A[i][j] * x[j]
    // Note: x has already been updated in previous step, so use updated x
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        double *A_row = A + i * n;
        for (j = 0; j < n; ++j) {
            sum += A_row[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
