#include <math.h>

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y) {
    // Process each row
    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        long start = rowptr[i];
        long end = rowptr[i + 1];
        
        // Accumulate the dot product for this row
        for (long k = start; k < end; k++) {
            sum += val[k] * x[col[k]];
        }
        
        // Store result
        y[i] = sum;
    }
}
