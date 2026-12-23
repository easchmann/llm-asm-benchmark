#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A(i,j) <- A(i,j) + u1(i)*v1(j) + u2(i)*v2(j) */
    for (i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Arow = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            Arow[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* x(i) <- x(i) + z(i) */
    for (i = 0; i < n; i++) {
        x[i] += z[i];
    }

    /* x(i) <- x(i) + beta * sum_j A(j,i) * y(j)
       Traversed column-free by swapping loop order: for each row j of A,
       accumulate A(j,i)*y(j) into every x(i). */
    for (j = 0; j < n; j++) {
        double yj = y[j];
        const double *Arow = A + (size_t)j * (size_t)n;
        for (i = 0; i < n; i++) {
            x[i] += beta * Arow[i] * yj;
        }
    }

    /* w(i) <- w(i) + alpha * sum_j A(i,j) * x(j) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        const double *Arow = A + (size_t)i * (size_t)n;
        for (j = 0; j < n; j++) {
            sum += Arow[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
