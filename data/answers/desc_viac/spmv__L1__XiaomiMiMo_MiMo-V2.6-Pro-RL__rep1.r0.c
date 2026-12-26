/*
 * spmv: y <- A * x   (A stored in compressed sparse row format)
 *
 *   rowptr[0 .. nrows]   :  rowptr[i] .. rowptr[i+1]-1 is the slice of
 *                           col[]/val[] holding the nonzeros of row i
 *                           (rows may be empty)
 *   col[0 .. nnz-1]      :  column index of each nonzero
 *   val[0 .. nnz-1]      :  value of each nonzero
 *   x[0 .. ncols-1]      :  dense input vector
 *   y[0 .. nrows-1]      :  dense output vector (write only)
 *
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * The arrays rowptr, col, val, x and y are guaranteed not to overlap.  The
 * local aliases below are therefore declared 'restrict', which lets the
 * compiler keep pointers/note no aliases and schedule the indirect loads of
 * x[] freely.
 *
 * Each row sum is accumulated in four independent chains.  This only
 * reassociates the floating point additions (identical result up to rounding)
 * but removes the serial accumulation dependency that would otherwise make the
 * inner loop cost one element per FMA latency.  Partial sums are combined as
 * (s0+s1)+(s2+s3).
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    (void)ncols;

    const long    * restrict rp = rowptr;
    const long    * restrict cp = col;
    const double  * restrict ap = val;
    const double  * restrict xp = x;
    double        * restrict yp = y;

    long i;
    for (i = 0; i < nrows; ++i) {
        const long k1 = rp[i + 1];
        long k = rp[i];

        /* number of nonzeros in this row that go to the unrolled part */
        const long kmain = k1 - ((k1 - k) & 3L);

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

        for (; k < kmain; k += 4) {
            s0 += ap[k    ] * xp[cp[k    ]];
            s1 += ap[k + 1] * xp[cp[k + 1]];
            s2 += ap[k + 2] * xp[cp[k + 2]];
            s3 += ap[k + 3] * xp[cp[k + 3]];
        }

        /* 0..3 remaining nonzeros */
        for (; k < k1; ++k) {
            s0 += ap[k] * xp[cp[k]];
        }

        /* empty rows (k == k1 from the start) correctly yield 0.0 */
        yp[i] = (s0 + s1) + (s2 + s3);
    }
}
