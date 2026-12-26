void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;

    for (long i = 0; i < nrows; ++i) {
        double sum = 0.0;
        const long end = rowptr[i + 1];

        for (long j = rowptr[i]; j < end; ++j) {
            sum += val[j] * x[col[j]];
        }

        y[i] = sum;
    }
}
