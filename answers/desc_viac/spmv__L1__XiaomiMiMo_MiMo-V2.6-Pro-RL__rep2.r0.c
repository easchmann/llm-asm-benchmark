/*
 * spmv -- sparse matrix-vector product  y := A * x
 *
 * A is nrows x ncols, stored in compressed sparse row (CSR) format:
 *   rowptr has nrows+1 entries; the nonzeros of row i occupy positions
 *   rowptr[i] .. rowptr[i+1]-1 of col and val.  Rows may be empty.
 *
 * For every row i:
 *   y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 * with the empty-row sum being 0.0.
 *
 * Plain C11, no external headers required.
 *
 * Notes on the implementation
 *  - The caller guarantees that none of the arrays alias each other,
 *    so local "restrict" pointers are used to let the compiler optimize
 *    the stores to y against the loads from x / col / val.
 *  - The summation is performed strictly left to right in increasing k,
 *    exactly like the reference formulation above, so the result is the
 *    same regardless of how the loop is unrolled by the compiler.
 *  - The inner loop is unrolled by 4 (with a small epilogue) only to cut
 *    down loop overhead and let independent loads be issued; the
 *    additions are still applied one after another in the original
 *    order, so no accumulation order is changed.
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    const long * restrict rp = rowptr;
    const long * restrict cp = col;
    const double * restrict vp = val;
    const double * restrict xp = x;
    double * restrict yp = y;

    long i;

    /* ncols is not needed for the computation itself (col[] holds valid
       column indices by contract). */
    (void)ncols;

    for (i = 0; i < nrows; ++i) {
        long k = rp[i];
        const long kend = rp[i + 1];
        double s = 0.0;

        /* Main part: 4 nonzeros per iteration.  The add chain stays in
           the natural order s = (...((s + t0) + t1) + t2) + t3. */
        for (; kend - k >= 4; k += 4) {
            s += vp[k]     * xp[cp[k]];
            s += vp[k + 1] * xp[cp[k + 1]];
            s += vp[k + 2] * xp[cp[k + 2]];
            s += vp[k + 3] * xp[cp[k + 3]];
        }

        /* Remainder (0..3 nonzeros; also the only loop for short rows). */
        for (; k < kend; ++k) {
            s += vp[k] * xp[cp[k]];
        }

        /* Always written, so empty rows yield exactly 0.0 (never
           whatever y contained before). */
        yp[i] = s;
    }
}
