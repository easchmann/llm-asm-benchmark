#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols is not needed for CSR traversal */

    for (long i = 0; i < nrows; i++) {
        long k0 = rowptr[i];
        long k1 = rowptr[i + 1];
        double s = 0.0;

        for (long k = k0; k < k1; k++) {
            s += val[k] * x[col[k]];
        }

        y[i] = s;
    }
}
