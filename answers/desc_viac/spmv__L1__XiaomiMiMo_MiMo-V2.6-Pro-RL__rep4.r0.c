/*
 * spmv.c
 *
 * Sparse matrix-vector product y = A*x for a matrix A in compressed sparse
 * row (CSR) format.
 *
 *     y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Rows may be empty (rowptr[i] == rowptr[i+1]); in that case y[i] is set to
 * zero.  The summation is performed in the specified order (one double
 * accumulator per row), which requires no reassociation of the additions and
 * keeps the result deterministic.
 *
 * Plain C11, no external dependencies.
 */

void spmv(long nrows, long ncols,
          const long *rowptr,
          const long *col,
          const double *val,
          const double *x,
          double *y)
{
    long i;
    long begin;

    (void)ncols; /* the column bound is only needed to size x, which the
                    column indices are guaranteed to respect */

    begin = rowptr[0];

    for (i = 0; i < nrows; ++i) {
        const long end = rowptr[i + 1];
        const long n = end - begin;   /* number of nonzeros in this row */

        if (n > 0) {
            const long *cp = col + begin;
            const double *vp = val + begin;
            double sum = 0.0;
            long k;

            for (k = 0; k < n; ++k) {
                sum += vp[k] * x[cp[k]];
            }
            y[i] = sum;
        } else {
            /* empty row */
            y[i] = 0.0;
        }

        begin = end;
    }
}
