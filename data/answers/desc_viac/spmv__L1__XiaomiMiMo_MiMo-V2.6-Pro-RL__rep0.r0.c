/* ---------------------------------------------------------------------------
 * spmv  --  y = A * x  for a sparse matrix A in compressed sparse row (CSR).
 *
 *   rowptr : rowptr[0 .. nrows]  pointers into col/val; row i owns k in
 *            [ rowptr[i], rowptr[i+1] )
 *   col    : column index of the k-th nonzero
 *   val    : value      of the k-th nonzero
 *   x      : input vector,  ncols entries
 *   y      : output vector, nrows entries (initial contents undefined)
 *
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Rows may be empty; they must yield 0.
 * --------------------------------------------------------------------------- */

void spmv(long nrows,
          long ncols,
          const long   *rowptr,
          const long   *col,
          const double *val,
          const double *x,
          double       *y)
{
    /* The caller guarantees that the arrays do not overlap, so restricting the
       local pointers lets the compiler hoist loads and reorder freely. */
    const long   *restrict rp = rowptr;
    const long   *restrict ci = col;
    const double *restrict vv = val;
    const double *restrict xx = x;
    double       *restrict yy = y;

    const long pf = 8;            /* prefetch distance (in nonzeros) for x */
    long i;

    (void)ncols;                  /* column count is not needed here */

    for (i = 0; i < nrows; ++i) {
        long       k   = rp[i];
        const long end = rp[i + 1];

        /* Four independent accumulators break the serial dependence on the
           running sum, so the FMA chain no longer limits the row. gcc can also
           vectorise these independent accumulations. */
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

        const long lim = end - 4;
        for (; k <= lim; k += 4) {
            /* Work only on indices known to lie inside the row (and hence
               inside col/val), so the prefetch never reads out of bounds. */
            if (k + pf + 4 <= end) {
                __builtin_prefetch(xx + ci[k + pf    ], 0, 1);
                __builtin_prefetch(xx + ci[k + pf + 1], 0, 1);
                __builtin_prefetch(xx + ci[k + pf + 2], 0, 1);
                __builtin_prefetch(xx + ci[k + pf + 3], 0, 1);
            }

            s0 += vv[k    ] * xx[ci[k    ]];
            s1 += vv[k + 1] * xx[ci[k + 1]];
            s2 += vv[k + 2] * xx[ci[k + 2]];
            s3 += vv[k + 3] * xx[ci[k + 3]];
        }

        /* Tail (rows shorter than four nonzeros land here entirely). */
        for (; k < end; ++k) {
            s0 += vv[k] * xx[ci[k]];
        }

        yy[i] = (s0 + s1) + (s2 + s3);
    }
}
