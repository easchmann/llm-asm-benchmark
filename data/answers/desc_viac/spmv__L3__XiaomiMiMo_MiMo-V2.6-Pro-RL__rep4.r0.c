/*
 * spmv.c -- sparse matrix-vector product y = A * x
 *
 * A is stored in compressed sparse row (CSR) format:
 *   rowptr[0..nrows]   : index of the first nonzero of each row;
 *                        rowptr[nrows] == total number of nonzeros
 *   col[0..nnz-1]      : column index of each stored nonzero
 *   val[0..nnz-1]      : value of each stored nonzero
 *   x[0..ncols-1]      : input vector
 *   y[0..nrows-1]      : output vector (fully overwritten)
 *
 * Plain C11, no external headers needed.
 */

void spmv(long nrows,
          long ncols,
          const long * restrict rowptr,
          const long * restrict col,
          const double * restrict val,
          const double * restrict x,
          double * restrict y)
{
    long i;
    long rb, re;

    (void)ncols;   /* the column count is implied by the CSR structure */

    for (i = 0; i < nrows; ++i) {
        double s;

        rb = rowptr[i];
        re = rowptr[i + 1];

        s = 0.0;
        /* rows may be empty; in that case re == rb and s stays 0.0 */
        for (; rb < re; ++rb) {
            s += val[rb] * x[col[rb]];
        }

        y[i] = s;
    }
}
