/*
 * spmv.c -- y = A * x for a nrows x ncols matrix A stored in CSR format.
 *
 *   rowptr : nrows+1 entries; the nonzeros of row i occupy the slots
 *            rowptr[i] ... rowptr[i+1]-1 of col[] and val[]
 *   col    : column index of each nonzero
 *   val    : value of each nonzero
 *   x      : input vector  (ncols entries)
 *   y      : output vector (nrows entries)
 *
 * Each row is accumulated strictly in the natural nonzero order
 * (k = rowptr[i], rowptr[i]+1, ...), i.e. with exactly the operations of
 * the defining reference loop, so the produced values are numerically
 * identical to it.  Everything else below -- restrict-qualified views of
 * the (non-overlapping) arrays, a flat two-part inner loop and software
 * prefetching of the randomly gathered x[] entries -- only reduces
 * overhead and hides memory latency; it never changes the arithmetic.
 */

#if defined(__GNUC__) || defined(__clang__)
#define SPMV_PREFETCH(p) __builtin_prefetch((const void *)(p), 0, 3)
#else
#define SPMV_PREFETCH(p) ((void)0)
#endif

void spmv(long nrows, long ncols,
          const long *rowptr,
          const long *col,
          const double *val,
          const double *x,
          double *y)
{
    /* The five arrays are guaranteed not to overlap: let the compiler know. */
    const long   * restrict rp = rowptr;
    const long   * restrict cp = col;
    const double * restrict vp = val;
    const double * restrict xx = x;
    double       * restrict yy = y;

    const long nnz = rp[nrows];

    /*
     * Look-ahead distance (in nonzeros) for prefetching the entries of x[]
     * that the inner loop will gather a few iterations later.  A prefetch
     * costs one extra load of col[] per nonzero, so it is only enabled for
     * big problems whose x[] vector is unlikely to be cache resident.
     */
    long dist = 0;
    if (nnz >= 100000 && ncols >= 65536)
        dist = 32;

    /* Largest k for which cp[k + dist] is still a valid slot. */
    const long kmax = (dist != 0) ? nnz - dist : 0;

    for (long i = 0; i < nrows; ++i) {
        long k = rp[i];
        const long ke = rp[i + 1];
        double s = 0.0;

        /* Portion of the row for which the look-ahead prefetch is valid. */
        const long km = (ke < kmax) ? ke : kmax;
        for (; k < km; ++k) {
            SPMV_PREFETCH(xx + cp[k + dist]);
            s += vp[k] * xx[cp[k]];
        }

        /* Rest of the row (or the whole row when prefetching is disabled). */
        for (; k < ke; ++k)
            s += vp[k] * xx[cp[k]];

        yy[i] = s;
    }
}
