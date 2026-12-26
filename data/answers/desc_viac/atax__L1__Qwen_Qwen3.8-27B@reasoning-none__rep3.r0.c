#include <string.h>

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    /* Set every element of y to 0 */
    memset(y, 0, n * sizeof(double));

    /* For each row i of A: */
    for (long i = 0; i < m; i++) {
        /* tmp[i] <- sum over j of A[i][j] * x[j] */
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += A_row[j] * x[j];
        }
        tmp[i] = sum;

        /* For each column j of A: y[j] <- y[j] + A[i][j] * tmp[i] */
        double t = tmp[i];
        for (long j = 0; j < n; j++) {
            y[j] += A_row[j] * t;
        }
    }
}
