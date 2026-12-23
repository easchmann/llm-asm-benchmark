void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols is not needed for the CSR traversal */

    for (long i = 0; i < nrows; i++) {
        double sum = 0.0;
        const long row_end = rowptr[i + 1];
        for (long j = rowptr[i]; j < row_end; j++) {
            sum += val[j] * x[col[j]];
        }
        y[i] = sum;
    }
}
