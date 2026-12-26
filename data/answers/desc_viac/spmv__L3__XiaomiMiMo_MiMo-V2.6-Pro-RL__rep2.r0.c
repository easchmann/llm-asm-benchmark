/* spmv.c
 *
 * Sparse matrix-vector product y = A * x, with A in Compressed Sparse Row
 * (CSR) format.
 *
 *   A is nrows x ncols.
 *   Nonzeros of row i occupy positions rowptr[i] .. rowptr[i+1]-1 of
 *   col (column index) and val (corresponding value).
 *   rows may be empty.
 *
 * Plain C11, no library dependencies.
 */

void spmv(long nrows,
          long ncols,
          const long   *restrict rowptr,
          const long   *restrict col,
          const double *restrict val,
          const double *restrict x,
          double       *restrict y)
{
    (void)ncols;   /* only used conceptually to bound x's length */

    for (long i = 0; i < nrows; ++i) {
        const long k_begin = rowptr[i];
        const long k_end   = rowptr[i + 1];

        double sum = 0.0;
        for (long k = k_begin; k < k_end; ++k) {
            sum += val[k] * x[col[k]];
        }
        y[i] = sum;
    }
}
