#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    for (long i = 0; i < nrows; i++) {
        double s = 0.0;
        long row_start = rowptr[i];
        long row_end = rowptr[i + 1];
        for (long k = row_start; k < row_end; k++) {
            s += val[k] * x[col[k]];
        }
        y[i] = s;
    }
}
