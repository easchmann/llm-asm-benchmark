/*
 *  spmv.c  --  y = A*x for a matrix A stored in compressed sparse row
 *  (CSR) format.
 *
 *  The inner loop is unrolled by four and uses four independent floating
 *  point accumulators.  The additions along one accumulator chain cannot
 *  overlap, so a naive walk over a row stalls on the FP add latency even
 *  though the loads of col[], val[] and x[] are all independent.  Four
 *  accumulators keep four such chains in flight, which hides the add
 *  latency behind the few memory accesses performed per nonzero and gives
 *  the compiler a straight-line body it can schedule well (and vectorise
 *  where it is profitable) without any SIMD intrinsics.  Remaining
 *  nonzeros of a row are added in the tail loop.
 *
 *  (ncols is only needed to bound x[]; it is unused.)
 */

void spmv(long nrows, long ncols,
          const long *rowptr,
          const long *col,
          const double *val,
          const double *x,
          double *y)
{
    /* Local restrict copies let the optimiser assume no aliasing between
       the arrays while keeping the required, exact public signature. */
    const long   * restrict rp = rowptr;
    const long   * restrict ci = col;
    const double * restrict aa = val;
    const double * restrict xx = x;
    double       * restrict yy = y;

    (void)ncols;

    for (long i = 0; i < nrows; ++i) {
        const long k0 = rp[i];
        const long k1 = rp[i + 1];
        const long n  = k1 - k0;

        if (n == 0) {
            yy[i] = 0.0;
            continue;
        }

        if (n == 1) {
            yy[i] = aa[k0] * xx[ci[k0]];
            continue;
        }

        /*
         * Four independent accumulators, processing nonzeros in groups of
         * four.  k4 is the first leftover nonzero (n rounded down to a
         * multiple of four).
         */
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        const long k4 = k0 + (n & ~3L);

        for (long k = k0; k < k4; k += 4) {
            const long   c0 = ci[k],     c1 = ci[k + 1];
            const long   c2 = ci[k + 2], c3 = ci[k + 3];
            const double v0 = aa[k],     v1 = aa[k + 1];
            const double v2 = aa[k + 2], v3 = aa[k + 3];

            s0 += v0 * xx[c0];
            s1 += v1 * xx[c1];
            s2 += v2 * xx[c2];
            s3 += v3 * xx[c3];
        }

        double s = (s0 + s1) + (s2 + s3);

        for (long k = k4; k < k1; ++k) {
            s += aa[k] * xx[ci[k]];
        }

        yy[i] = s;
    }
}
