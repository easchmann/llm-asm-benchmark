void spmv(long nrows, long ncols,
          const long *rowptr, const long *col, const double *val,
          const double *x, double *y)
{
    long i;

    /* ncols is not otherwise needed: valid CSR column indices satisfy
       0 <= col[k] < ncols, which is a precondition of the format. */
    (void)ncols;

    for (i = 0; i < nrows; ++i) {
        const long start = rowptr[i];
        const long end   = rowptr[i + 1];
        double s = 0.0;
        long k;

        for (k = start; k < end; ++k) {
            s += val[k] * x[col[k]];
        }

        /* Rows with rowptr[i] == rowptr[i+1] are empty: y[i] = 0.0. */
        y[i] = s;
    }
}
