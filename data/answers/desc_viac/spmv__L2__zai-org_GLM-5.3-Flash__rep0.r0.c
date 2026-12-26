void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;
    for (long i = 0; i < nrows; i++) {
        double row_sum = 0.0;
        long k_end = rowptr[i + 1];
        for (long k = rowptr[i]; k < k_end; k++) {
            row_sum += val[k] * x[col[k]];
        }
        y[i] = row_sum;
    }
}
