void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    long i;
    for (i = 0; i < nrows; i++) {
        double sum = 0.0;
        long start = rowptr[i];
        long end = rowptr[i + 1];
        long k;
        for (k = start; k < end; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
