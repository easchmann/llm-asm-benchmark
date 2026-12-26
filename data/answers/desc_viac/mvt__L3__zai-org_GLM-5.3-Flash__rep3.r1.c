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

    /* x2 += A^T * y_2 : x2[i] = sum_j A[j][i]*y_2[j].
       Traverse A row-by-row (sequential access) and scatter into x2. */
    for (j = 0; j < nn; ++j) {
        const double y2j = y_2[j];
        const double *row = A + j * nn; /* A[j][i] = row[i] */
        double *x2p = x2;
        for (i = 0; i < nn; ++i) {
            x2p[i] += row[i] * y2j;
        }
    }
}
