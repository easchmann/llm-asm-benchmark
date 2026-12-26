/*
 * spmv - sparse matrix-vector product  y = M * x
 *
 * M is given in compressed sparse row (CSR) format:
 *   rowptr : length nrows+1, row i occupies positions rowptr[i] .. rowptr[i+1]-1
 *   col    : column index of each nonzero
 *   val    : value of each nonzero
 *
 * x has ncols elements, y has nrows elements (output only).
 */

void spmv(long nrows, long ncols,
          const long *rowptr, const long *col, const double *val,
          const double *x, double *y)
{
    (void)ncols;

    /* None of the arrays overlap, so restrict may be used to help alias analysis. */
    const long   * restrict rp = rowptr;
    const long   * restrict ci = col;
    const double * restrict av = val;
    const double * restrict xv = x;
    double       * restrict yv = y;

    long start = rp[0];

    for (long i = 0; i < nrows; ++i) {
        const long end = rp[i + 1];

        /* Rows may be empty; the accumulator below is then simply 0.0. */
        double s = 0.0;
        for (long k = start; k < end; ++k) {
            s += av[k] * xv[ci[k]];
        }
        yv[i] = s;

        start = end;
    }
}
