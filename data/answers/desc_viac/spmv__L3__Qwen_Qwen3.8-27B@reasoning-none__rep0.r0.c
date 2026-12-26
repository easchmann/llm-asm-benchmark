#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    long i, j;
    for (i = 0; i < nrows; i++) {
        double sum = 0.0;
        for (j = rowptr[i]; j < rowptr[i + 1]; j++) {
            sum += val[j] * x[col[j]];
        }
        y[i] = sum;
    }
}
