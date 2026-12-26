/*
 * spmv.c -- Sparse matrix-vector product y = M x (CSR format, C11).
 *
 * Matrix M has nrows rows and ncols columns.
 * rowptr: nrows+1 entries; row i's nonzeros occupy positions
 *         rowptr[i] .. rowptr[i+1]-1 of col and val.
 * Rows may be empty. y is output-only; its initial contents are undefined.
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* column count is implicit in the col indices */

    for (long i = 0; i < nrows; ++i) {
        const long start = rowptr[i];
        const long end   = rowptr[i + 1];
        double sum = 0.0;

        for (long j = start; j < end; ++j) {
            sum += val[j] * x[col[j]];
        }

        y[i] = sum;
    }
}
