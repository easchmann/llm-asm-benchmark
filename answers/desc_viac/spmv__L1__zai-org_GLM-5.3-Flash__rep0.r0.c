#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;
    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        long k_begin = rowptr[i];
        long k_end = rowptr[i + 1];
        for (long k = k_begin; k < k_end; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
