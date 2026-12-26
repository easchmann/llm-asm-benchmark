void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    for (long i = 0; i < nrows; ++i) {
        double sum = 0.0;
        long row_start = rowptr[i];
        long row_end = rowptr[i + 1];
        for (long k = row_start; k < row_end; ++k) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
