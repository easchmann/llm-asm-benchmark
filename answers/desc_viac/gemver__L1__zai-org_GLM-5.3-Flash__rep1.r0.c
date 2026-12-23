#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Step 1: A <- A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *row = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            row[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* Step 2: x <- x + beta * A^T * y  (A here is the updated A) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[(size_t)j * (size_t)n + (size_t)i] * y[j];
        }
        x[i] += beta * sum;
    }

    /* Step 3: x <- x + z */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* Step 4: w <- w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *row = A + (size_t)i * (size_t)n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += row[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
