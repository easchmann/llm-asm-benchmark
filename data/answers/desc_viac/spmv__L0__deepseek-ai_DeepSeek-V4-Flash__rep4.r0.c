#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y) {
    for (long i = 0; i < nrows; i++) {
        double s = 0.0;
        long start = rowptr[i];
        long end = rowptr[i + 1];
        for (long k = start; k < end; k++) {
            s += val[k] * x[col[k]];
        }
        y[i] = s;
    }
}
