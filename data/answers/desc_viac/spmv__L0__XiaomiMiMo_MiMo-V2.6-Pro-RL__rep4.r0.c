/* spmv.c
 *
 * y = A * x  for a sparse matrix A stored in CSR format
 * (rowptr/col are 64-bit signed indices), y is an output array.
 *
 * The result is produced in exactly the same order of floating-point
 * operations as
 *
 *     for (i...) { double s = 0.0;
 *                  for (k = rowptr[i]; k < rowptr[i+1]; k++)
 *                      s += val[k] * x[col[k]];
 *                  y[i] = s; }
 *
 * i.e. one non-zero at a time in ascending k, so the values written to y are
 * bit-for-bit identical; only the *schedule* of the memory accesses is
 * changed.  The stores/loads of val and col are strictly sequential and are
 * handled by the ordinary stream hardware prefetchers, while the random
 * gather x[col[k]] is the expensive access: its indirection is issued a
 * controlled distance ahead of the use with explicit software prefetches, so
 * the load latency happens in parallel with useful work instead of stalling
 * the loop-carried dependency  s += ...
 */

#define SPV_PREF_DIST 32

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    const double *__restrict xv = x;

    (void)ncols;             /* not needed; sizes are given at run time */

    for (long i = 0; i < nrows; ++i) {
        const long rb = rowptr[i];
        const long re = rowptr[i + 1];

        if (rb >= re) {                  /* empty row */
            y[i] = 0.0;
            continue;
        }

        double s = 0.0;
        long k = rb;

        if (re - rb > SPV_PREF_DIST) {
            long d;

            /* Prologue: start the gathers of the first non-zeros.  All these
               indices are inside [rb, re), so no access can run off the end. */
            for (d = 0; d < SPV_PREF_DIST; ++d) {
                __builtin_prefetch(xv + col[rb + d], 0, 3);
                __builtin_prefetch(val + rb + d, 0, 0);
            }

            /* Main part: consume non-zero k while warming up non-zero
               k + SPV_PREF_DIST (indices kept in [rb, re) as well). */
            for (; k + SPV_PREF_DIST < re; ++k) {
                s += val[k] * xv[col[k]];
                __builtin_prefetch(xv + col[k + SPV_PREF_DIST], 0, 3);
                __builtin_prefetch(val + k + SPV_PREF_DIST, 0, 0);
            }
        }

        /* Tail: remaining non-zeros (all of them for short rows). */
        for (; k < re; ++k)
            s += val[k] * xv[col[k]];

        y[i] = s;
    }
}
