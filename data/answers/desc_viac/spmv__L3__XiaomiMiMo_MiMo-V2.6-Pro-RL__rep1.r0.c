/*  spmv.c
 *
 *  Sparse matrix - dense vector product for a matrix stored in
 *  compressed sparse row (CSR) format:
 *
 *      y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1}  val[k] * x[col[k]]
 *
 *  rowptr has nrows+1 entries, col[] / val[] hold the column index and the
 *  value of each stored non-zero.  Rows may be empty; the corresponding
 *  element of y is set to 0.
 *
 *  No standard library headers are required.
 */

void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    /* Local copies carrying the restrict qualifier tell the compiler that
       the input arrays and the output array never overlap, so loads and the
       stored result are independent. */
    const long   * restrict rp  = rowptr;
    const long   * restrict cpa = col;
    const double * restrict va  = val;
    const double * restrict xa  = x;
    double       * restrict ya  = y;

    long i;

    (void)ncols;   /* the column bound is implicit in the stored indices */

    for (i = 0; i < nrows; ++i) {

        /* Number of stored non-zeros of this row.  A negative value cannot
           occur for a valid CSR structure, but then the loops are skipped
           and the row gets a zero result instead of garbage. */
        long n = rp[i + 1] - rp[i];

        const long   *cp = cpa + rp[i];
        const double *w  = va  + rp[i];

        /* Four independent accumulators: they remove the serial floating
           point dependency chain and give the compiler plenty of
           instruction level parallelism (auto-vectorisation may also pick
           this loop up on targets with gather support). */
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;

        for (; n >= 4; n -= 4) {
            s0 += w[0] * xa[cp[0]];
            s1 += w[1] * xa[cp[1]];
            s2 += w[2] * xa[cp[2]];
            s3 += w[3] * xa[cp[3]];
            w  += 4;
            cp += 4;
        }

        /* Remainder (this loop is also the whole row when it is short). */
        for (; n > 0; --n) {
            s0 += w[0] * xa[cp[0]];
            ++w;
            ++cp;
        }

        /* Empty row: all four sums stay 0.0. */
        ya[i] = (s0 + s1) + (s2 + s3);
    }
}
