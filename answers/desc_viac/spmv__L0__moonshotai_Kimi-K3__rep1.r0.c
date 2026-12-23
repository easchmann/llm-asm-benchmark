void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols; /* ncols is not needed for the computation */

    for (long i = 0; i < nrows; i++) {
        double s = 0.0;
        long k = rowptr[i];
        const long end = rowptr[i + 1];
        for (; k < end; k++)
            s += val[k] * x[col[k]];
        y[i] = s;
    }
}
