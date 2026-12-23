/* trmv:  y = L * x  with L lower triangular (row-major, n x n).
 *
 * L is stored row-major: L(i,j) lives at index i*n + j.  Only the entries
 * with j <= i are part of the matrix; the entries above the diagonal are
 * never read.  x and y hold n elements each and do not overlap.
 *
 * y = sum_{j=0..i} L(i,j) * x(j)   for i = 0 .. n-1
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    /* The caller guarantees that L, x and y are disjoint.  Copying the
     * parameters into restrict-qualified locals is what lets the compiler
     * keep the loads of L and x independent of the stores into y. */
    const double *restrict Lp = L;
    const double *restrict xp = x;
    double *restrict yp = y;

    for (long i = 0; i < n; ++i) {
        /* row i, of which only the first i+1 entries are meaningful */
        const double *row = Lp + i * n;
        const double *q   = xp;
        const long len = i + 1;

        /* Eight independent accumulators: eight separate dependency
         * chains remove the serial latency of the reduction. */
        double a0 = 0.0, a1 = 0.0, a2 = 0.0, a3 = 0.0;
        double a4 = 0.0, a5 = 0.0, a6 = 0.0, a7 = 0.0;

        long j = 0;
        for (; j + 8 <= len; j += 8) {
            a0 += row[0] * q[0];
            a1 += row[1] * q[1];
            a2 += row[2] * q[2];
            a3 += row[3] * q[3];
            a4 += row[4] * q[4];
            a5 += row[5] * q[5];
            a6 += row[6] * q[6];
            a7 += row[7] * q[7];
            row += 8;
            q   += 8;
        }

        /* balanced tree recombination of the eight partial sums */
        double s = (a0 + a1) + (a2 + a3);
        s += (a4 + a5) + (a6 + a7);

        /* at most seven remaining elements */
        for (; j < len; ++j)
            s += *row++ * *q++;

        yp[i] = s;
    }
}
