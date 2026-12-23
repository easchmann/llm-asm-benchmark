/* Sparse matrix-vector product for a matrix in CSR format.
 *
 *   y[i] = sum_{k = rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * The accumulate order (and hence the rounding of every addition) is
 * exactly the order given in the specification: within a row the running
 * sum is updated once per nonzero, left to right.  Consequently every
 * row's result is bitwise identical to the reference loop, independently
 * of how the compiler decides to unroll.
 */

void spmv(long nrows, long ncols,
          const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols;   /* column indices are valid by assumption */

    for (long i = 0; i < nrows; ++i) {
        const long k0 = rowptr[i];
        const long k1 = rowptr[i + 1];

        double s = 0.0;

        const double *vp = val + k0;
        const long   *cp = col + k0;
        const long   *ce = col + k1;

        /* Main part: 8 nonzeros per iteration.  The products are cheap to
           schedule early (all gathers are independent), while the additions
           are kept strictly sequential, so no re-association happens.
           The pointer difference form avoids forming out-of-range pointers. */
        while (ce - cp >= 8) {
            s += vp[0] * x[cp[0]];
            s += vp[1] * x[cp[1]];
            s += vp[2] * x[cp[2]];
            s += vp[3] * x[cp[3]];
            s += vp[4] * x[cp[4]];
            s += vp[5] * x[cp[5]];
            s += vp[6] * x[cp[6]];
            s += vp[7] * x[cp[7]];
            vp += 8;
            cp += 8;
        }

        /* Tail: remaining 0..7 nonzeros of the row. */
        while (cp != ce) {
            s += *vp * x[*cp];
            ++vp;
            ++cp;
        }

        /* Empty rows fall out of the loops with s = 0.0, as specified. */
        y[i] = s;
    }
}
