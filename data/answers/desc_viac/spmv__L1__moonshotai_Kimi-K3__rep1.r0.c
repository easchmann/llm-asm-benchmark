void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols is not needed for the computation */

    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        const long start = rowptr[i];
        const long end = rowptr[i + 1];
        for (long k = start; k < end; k++) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
