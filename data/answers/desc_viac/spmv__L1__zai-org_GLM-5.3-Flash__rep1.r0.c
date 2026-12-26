#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols is not needed for the CSR traversal itself */
    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        long k0 = rowptr[i];
        long k1 = rowptr[i + 1];
        for (long k = k0; k < k1; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
