#include <stddef.h>
#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols;

    for (long i = 0; i < nrows; i++) {
        long k = rowptr[i];
        long end = rowptr[i + 1];

        double s0 = 0.0;
        double s1 = 0.0;
        double s2 = 0.0;
        double s3 = 0.0;

        long k4 = end - 3;
        for (; k < k4; k += 4) {
            s0 += val[k]     * x[col[k]];
            s1 += val[k + 1] * x[col[k + 1]];
            s2 += val[k + 2] * x[col[k + 2]];
            s3 += val[k + 3] * x[col[k + 3]];
        }
        for (; k < end; k++) {
            s0 += val[k] * x[col[k]];
        }

        y[i] = s0 + s1 + s2 + s3;
    }
}
