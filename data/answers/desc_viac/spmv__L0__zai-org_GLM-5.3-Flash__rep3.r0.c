#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols not needed for CSR traversal */
    for (long i = 0; i < nrows; i++) {
        double s = 0.0;
        long k = rowptr[i];
        long e = rowptr[i + 1];
        for (; k < e; k++)
            s += val[k] * x[col[k]];
        y[i] = s;
    }
}
