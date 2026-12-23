#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1 = x1 + A * y_1 */
    for (i = 0; i < n; i++) {
        long base = i * n;
        double acc = x1[i];
        for (j = 0; j < n; j++) {
            acc += A[base + j] * y_1[j];
        }
        x1[i] = acc;
    }

    /* x2 = x2 + A^T * y_2
       Iterate over A row-major so that A[base + j] accesses are
       contiguous; each row update adds A[i][j] * y_2[i] into x2[j]. */
    for (i = 0; i < n; i++) {
        long base = i * n;
        double yi = y_2[i];
        for (j = 0; j < n; j++) {
            x2[j] += A[base + j] * yi;
        }
    }
}
