/*
 * spmv -- sparse matrix-vector product with the matrix in CSR format.
 *
 *   y[i] = sum_{j = rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]]
 *
 * Row i may be empty (rowptr[i] == rowptr[i+1]), in which case y[i] is set
 * to +0.0.  The accumulation is done in increasing order of the nonzeros of
 * the row, exactly as a naive reference loop would.
 */

void spmv(long nrows, long ncols,
          const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    /* The caller guarantees that none of the arrays overlap; stating that
     * with restrict lets the compiler cache / reorder loads and stores. */
    const long   *restrict rp = rowptr;
    const long   *restrict ci = col;
    const double *restrict av = val;
    const double *restrict px = x;
    double       *restrict py = y;

    (void)ncols;   /* the column count is not needed for the product itself */

    for (long i = 0; i < nrows; ++i) {
        const long start = rp[i];
        const long end   = rp[i + 1];

        double s = 0.0;
        for (long j = start; j < end; ++j) {
            s += av[j] * px[ci[j]];
        }

        py[i] = s;
    }
}
