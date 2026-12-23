/* spmv.c - Sparse matrix-vector product for CSR format.
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* column count is not needed for the computation */

    for (long i = 0; i < nrows; i++) {
        const long begin = rowptr[i];
        const long end   = rowptr[i + 1];
        double sum = 0.0;

        for (long k = begin; k < end; k++) {
            sum += val[k] * x[col[k]];
        }

        y[i] = sum;
    }
}
