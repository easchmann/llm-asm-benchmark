#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;
    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        const long kstart = rowptr[i];
        const long kend = rowptr[i + 1];
        for (long k = kstart; k < kend; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
