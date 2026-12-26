#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;
    const long nn = n;

    /* x1 += A * y_1 : accumulate row sums locally, then add to x1 */
    for (i = 0; i < nn; ++i) {
        double sum = 0.0;
        const double *row = A + i * nn;
        for (j = 0; j < nn; ++j) {
            sum += row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* x2 += A^T * y_2 : column-wise traversal so memory access stays
       sequential across the row-major matrix */
    for (j = 0; j < nn; ++j) {
        const double y2j = y_2[j];
        if (y2j != 0.0) {
            const double *col = A + j; /* A[i][j] = col[i*nn] */
            double *x2p = x2;
            for (i = 0; i < nn; ++i) {
                x2p[i] += col[i * nn] * y2j;
            }
        }
    }
}
