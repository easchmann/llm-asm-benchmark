#include <stddef.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    for (long i = 0; i < nrows; ++i) {
        double sum = 0.0;
        long row_start = rowptr[i];
        long row_end = rowptr[i + 1];
        for (long j = row_start; j < row_end; ++j) {
            sum += val[j] * x[col[j]];
        }
        y[i] = sum;
    }
}
