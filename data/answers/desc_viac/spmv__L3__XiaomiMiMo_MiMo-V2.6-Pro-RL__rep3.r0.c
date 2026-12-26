/* spmv: y = A * x  for a sparse matrix A in compressed sparse row (CSR) form.
 *
 * CSR layout:
 *   rowptr has nrows+1 entries; the entries of row i occupy
 *   positions rowptr[i] .. rowptr[i+1]-1 of col[] and val[].
 *   Rows may be empty (rowptr[i] == rowptr[i+1]).
 *
 * The elements of each row are accumulated strictly left to right, in the
 * order in which they are stored; empty rows yield exactly +0.0.
 */

void spmv(long nrows, long ncols,
          const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* the column count is only needed for sizing x */

    for (long i = 0; i < nrows; ++i) {
        const long k0 = rowptr[i];
        const long k1 = rowptr[i + 1];

        double acc = 0.0;
        for (long k = k0; k < k1; ++k) {
            acc += val[k] * x[col[k]];
        }
        y[i] = acc;
    }
}
