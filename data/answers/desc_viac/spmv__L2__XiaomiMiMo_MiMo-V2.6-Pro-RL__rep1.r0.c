/* spmv.c
 *
 * Sparse matrix-vector product  y = M * x  for a matrix stored in CSR format.
 *
 *   M:     nrows x ncols sparse matrix
 *   rowptr: nrows+1 entries, row i occupies [rowptr[i], rowptr[i+1]) in col/val
 *   col:   column indices of the stored nonzeros
 *   val:   values of the stored nonzeros
 *   x:     input vector, length ncols
 *   y:     output vector, length nrows (fully overwritten)
 *
 * The accumulation order is exactly left to right within each row, so the
 * result is bit-identical to a straightforward reference implementation.
 */

void spmv(long nrows, long ncols,
          const long *rowptr,
          const long *col,
          const double *val,
          const double *x,
          double *y)
{
    /* The arrays are guaranteed not to overlap; local restrict pointers let
       the compiler reason about aliasing (in particular x vs. y). */
    const long *restrict rp = rowptr;
    const long *restrict cp = col;
    const double *restrict vp = val;
    const double *restrict xp = x;
    double *restrict yp = y;

    long i;

    (void)ncols;   /* dimension of x; no reference is required here */

    for (i = 0; i < nrows; ++i) {
        const long begin = rp[i];
        const long end   = rp[i + 1];
        long k;
        double sum = 0.0;

        for (k = begin; k < end; ++k) {
            sum += vp[k] * xp[cp[k]];
        }

        yp[i] = sum;   /* covers empty rows as well: sum stays 0.0 */
    }
}
