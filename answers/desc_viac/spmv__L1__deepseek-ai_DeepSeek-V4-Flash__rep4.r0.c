#include <math.h> /* included only as permitted, though not needed */

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y) {
    for (long i = 0; i < nrows; ++i) {
        double sum = 0.0;
        long start = rowptr[i];
        long end = rowptr[i+1];
        for (long k = start; k < end; ++k) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
