void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    long i;
    for (i = 0; i < nrows; i++) {
        double sum = 0.0;
        long k;
        for (k = rowptr[i]; k < rowptr[i + 1]; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
