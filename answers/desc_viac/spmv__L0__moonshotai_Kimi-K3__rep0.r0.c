/* spmv.c
 *
 * Sparse matrix-vector product (y = A*x) for a matrix stored in
 * compressed sparse row (CSR) format.
 *
 * Plain C11, no SIMD intrinsics, no inline assembly.
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* column count is not needed for the computation */

    for (long i = 0; i < nrows; i++) {
        const long kBegin = rowptr[i];
        const long kEnd   = rowptr[i + 1];
        double s = 0.0;

        for (long k = kBegin; k < kEnd; k++)
            s += val[k] * x[col[k]];

        y[i] = s;
    }
}
