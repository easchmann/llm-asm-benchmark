/* Sparse matrix-vector product: y = A * x, with A in CSR format. */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* not needed for the computation */

    for (long i = 0; i < nrows; i++) {
        const long row_start = rowptr[i];
        const long row_end   = rowptr[i + 1];
        double sum = 0.0;

        for (long k = row_start; k < row_end; k++) {
            sum += val[k] * x[col[k]];
        }

        y[i] = sum;
    }
}
