#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols;

    for (long i = 0; i < nrows; i++) {
        const long kbeg = rowptr[i];
        const long kend = rowptr[i + 1];

        double s = 0.0;
        for (long k = kbeg; k < kend; k++)
            s += val[k] * x[col[k]];

        y[i] = s;
    }
}
