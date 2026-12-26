/*
 * spmv: y = M*x
 *
 * M is an nrows x ncols matrix in compressed sparse row (CSR) format:
 *   rowptr[i] .. rowptr[i+1]-1  index the entries of row i
 *   col[k]                      column index of entry k
 *   val[k]                      value of entry k
 *
 * x has ncols elements; y has nrows elements and is output only.
 */

void spmv(long nrows,
          long ncols,
          const long *rowptr,
          const long *col,
          const double *val,
          const double *x,
          double *y)
{
    long i;

    /* x is only ever accessed through col[], so ncols is not needed here;
     * it is kept in the signature as specified. */
    (void)ncols;

    for (i = 0; i < nrows; ++i) {
        const long k0 = rowptr[i];
        const long n  = rowptr[i + 1] - k0;  /* number of entries in row i */
        const long *rowcol = col + k0;
        const double *rowval = val + k0;
        double s = 0.0;                     /* empty rows must give exactly +0.0 */
        long k;

        for (k = 0; k < n; ++k) {
            s += rowval[k] * x[rowcol[k]];
        }

        y[i] = s;
    }
}
