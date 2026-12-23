#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y) {
    for (long i = 0; i < nrows; ++i) {
        double sum = 0.0;
        long start = rowptr[i];
        long end = rowptr[i + 1];
        for (long j = start; j < end; ++j) {
            long col_idx = col[j];
            sum += val[j] * x[col_idx];
        }
        y[i] = sum;
    }
}
