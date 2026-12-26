/*  spmv -- dense-vector product with a sparse matrix stored in CSR format.
 *
 *      y[i] = sum( val[k] * x[col[k]] ,  k = rowptr[i] ... rowptr[i+1]-1 )
 *
 *  Layout:
 *      rowptr : nrows + 1 entries; row i is stored in positions
 *               rowptr[i] ... rowptr[i+1]-1 of col and val (rows may be empty).
 *      col    : column index (long) of every stored non-zero.
 *      val    : value (double) of every stored non-zero.
 *      x      : dense vector of length ncols (read only).
 *      y      : dense vector of length nrows (completely overwritten).
 *
 *  The five arrays are guaranteed not to overlap, so local restrict pointers
 *  tell the compiler so; it may then hoist/schedule the loads that feed the
 *  inner loop independently of the stores of the result.
 *
 *  Floating point addition is not associative, so the partial sums of a row
 *  are never re-associated: the additions always happen in increasing k
 *  order, exactly once each (the unrolling below only overlaps the loads and
 *  the multiplications, and keeps the accumulation strictly sequential).
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    const long *restrict rp = rowptr;
    const long *restrict ci = col;
    const double *restrict av = val;
    const double *restrict xv = x;
    double *restrict yv = y;

    (void)ncols; /* only the extent of x; the caller guarantees col[k] < ncols */

    for (long i = 0; i < nrows; ++i) {
        const long k0 = rp[i];
        const long k1 = rp[i + 1];
        double s = 0.0;          /* empty rows therefore store exactly +0.0 */

        if (k1 > k0) {
            const double *pv = av + k0;
            const double *const pv_end = av + k1;
            const long *pc = ci + k0;

            /* Two non-zeros per iteration: the two loads/multiplications are
             * independent of each other and of s, so the core can issue them
             * before the previous accumulation has finished.  The additions
             * keep the order  ((s + t0) + t1)  of the naive sequential loop. */
            while (pv_end - pv >= 2) {
                const double t0 = *pv++ * xv[*pc++];
                const double t1 = *pv++ * xv[*pc++];
                s = (s + t0) + t1;
            }

            /* Odd last element of the row, if any. */
            if (pv != pv_end) {
                s += *pv * xv[*pc];
            }
        }

        yv[i] = s;
    }
}
