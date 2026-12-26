/* C := alpha * A * A^t + beta * C, updating only the lower triangle of C
 * (j <= i).  Row-major layout: C is n x n, A is n x m.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    double *const restrict c = C;
    const double *const restrict a = A;

    /* (1) C <- beta * C for j <= i (diagonal included).  The multiplication is
     *     always performed, so the result is bit-identical to the reference
     *     for every input, including infinities and NaNs. */
    for (long i = 0; i < n; ++i) {
        double *ci = c + i * n;
        for (long j = 0; j <= i; ++j)
            ci[j] *= beta;
    }

    /* (2) C <- C + alpha * A * A^t for j <= i.
     *
     * For a fixed row pair (i, j) the update is the dot product of rows i and
     * j of A, so both rows are read sequentially (cache-line friendly) and the
     * accesses to C are a single element.
     *
     * For every (i, j) the sequence of arithmetic operations is exactly the
     * one of the reference code:
     *     s  = C(i,j);
     *     for k = 0..m-1:  s += (alpha * A(i,k)) * A(j,k);
     *     C(i,j) = s;
     * i.e. the same values are computed, in the same order.
     *
     * The j dimension is blocked so that the rows of A of the current block
     * stay in cache while all C(i,j), i >= j, belonging to the block are
     * updated.  The block width is derived from m at run time (the rows of A
     * together should occupy at most about 128 KiB). */
    long blk = 64;
    if (m > 0) {
        blk = 16384 / m;
        if (blk < 1) blk = 1;
        if (blk > 64) blk = 64;
    }
    if (blk > n) blk = n;

    for (long j0 = 0; j0 < n; j0 += blk) {
        long j1 = j0 + blk;
        if (j1 > n) j1 = n;

        const long jmax = j1 - 1;

        for (long i = j0; i < n; ++i) {
            const double *ai = a + i * m;
            double *ci = c + i * n;

            const long je = (i < jmax) ? i : jmax;

            for (long j = j0; j <= je; ++j) {
                const double *aj = a + j * m;
                double s = ci[j];

                for (long k = 0; k < m; ++k)
                    s += (alpha * ai[k]) * aj[k];

                ci[j] = s;
            }
        }
    }
}
