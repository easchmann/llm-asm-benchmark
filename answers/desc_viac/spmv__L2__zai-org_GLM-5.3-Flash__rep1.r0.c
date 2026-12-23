#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    long i, j;
    double s;

    ncols = ncols; /* (void)ncols: column count is implicit in x/col */

    for (i = 0; i < nrows; i++) {
        s = 0.0;
        long begin = rowptr[i];
        long end   = rowptr[i + 1];
        for (j = begin; j < end; j++) {
            s += val[j] * x[col[j]];
        }
        y[i] = s;
    }
}
