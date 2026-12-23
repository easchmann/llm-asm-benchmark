void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols; /* not needed for the computation */

    /* The caller guarantees the arrays do not overlap; restrict-qualified
       locals let the compiler exploit that. */
    const long   *restrict rp = rowptr;
    const long   *restrict c  = col;
    const double *restrict v  = val;
    const double *restrict xx = x;
    double       *restrict yy = y;

    for (long i = 0; i < nrows; i++) {
        const long kbeg = rp[i];
        const long kend = rp[i + 1];
        double sum = 0.0;

        for (long k = kbeg; k < kend; k++)
            sum += v[k] * xx[c[k]];

        yy[i] = sum;
    }
}
