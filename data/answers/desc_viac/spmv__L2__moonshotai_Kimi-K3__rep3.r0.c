void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;

    for (long i = 0; i < nrows; i++) {
        const long row_begin = rowptr[i];
        const long row_end = rowptr[i + 1];
        double sum = 0.0;

        for (long j = row_begin; j < row_end; j++) {
            sum += val[j] * x[col[j]];
        }

        y[i] = sum;
    }
}
