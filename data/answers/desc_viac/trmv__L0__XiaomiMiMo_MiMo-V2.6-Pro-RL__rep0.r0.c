/*
 * trmv - y = L*x where L is an n x n lower-triangular matrix in row-major
 * order (only the entries L[i*n + j] with j <= i are used; the rest is
 * ignored), x and y are length-n vectors and no array overlaps another.
 *
 * Design notes on performance:
 *
 * - The rows of L are walked exactly in the order in which they are stored,
 *   i.e. as one sequential stream over the lower triangle.  This is the best
 *   access pattern available to a row-major triangular product: the whole
 *   matrix is read once with full cache-line utilisation, which is what
 *   matters for a bandwidth-bound BLAS-2 operation.
 *
 * - The row inner product is split over four independent accumulators.  A
 *   single accumulator forms a serial dependency chain of multiplies/adds and
 *   the row loop would then be limited by the latency of the FMA instead of
 *   its throughput.  Four separate chains keep the floating-point pipes busy;
 *   the contents of x are naturally re-used while streaming a row.
 *
 * - A scalar tail of 0..3 elements cleans up rows whose length is not a
 *   multiple of four.  For short rows (near the top of L) it executes the
 *   whole row, which keeps the code branch-light and avoids special cases.
 *
 * The summation order differs from the reference loop only in the order in
 * which four partial sums are combined at the very end of each row; the
 * mathematical result is the same.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    /* Local restrict views let the compiler assume that y does not alias L/x,
       so that loads of the row and of x cannot be repeated around the y[i]
       store and the inner loop can be scheduled maximally. */
    const double * restrict Lr = L;
    const double * restrict xr = x;
    double * restrict yr = y;

    for (long i = 0; i < n; i++) {
        const double *row = Lr + i * n;   /* L[i][0 .. i] */
        const long len = i + 1;           /* number of live entries in the row */

        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        long j = 0;

        /* Main loop: 4 elements per iteration, 4 interleaved chains. */
        for (; j + 3 < len; j += 4) {
            s0 += row[j]     * xr[j];
            s1 += row[j + 1] * xr[j + 1];
            s2 += row[j + 2] * xr[j + 2];
            s3 += row[j + 3] * xr[j + 3];
        }

        /* Tail: 0..3 remaining elements (and whole row when len < 4). */
        for (; j < len; j++) {
            s0 += row[j] * xr[j];
        }

        yr[i] = s0 + (s1 + (s2 + s3));
    }
}
