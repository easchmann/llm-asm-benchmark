/*
 * trmv: y = L * x  for a lower-triangular L.
 *
 * L is n x n, row-major: element (i, j) lives at L[i*n + j].  Only the
 * entries with j <= i belong to the matrix; everything above the diagonal
 * must be ignored.  y is written completely (it is undefined on entry).
 *
 * The implementation loops over tiles of output rows, and within each tile
 * over chunks of columns.  That keeps the referenced slice of x and the
 * corresponding segment of a row of L in L1 cache when several rows of the
 * tile are processed one after the other.  Products are always accumulated
 * in strictly increasing column order, so the arithmetic sequence is exactly
 * the plain sequential one: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j].
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    const long RB = 32L;   /* rows per tile                       */
    const long CB = 256L;  /* columns per chunk inside a tile     */

    for (long r0 = 0L; r0 < n; r0 += RB) {
        long r1 = r0 + RB;
        if (r1 > n) r1 = n;                 /* rows r0 .. r1-1     */

        /* Establish the value of the output tile. */
        for (long i = r0; i < r1; ++i) {
            y[i] = 0.0;
        }

        /*
         * Row i < r1 only needs columns j <= i < r1, so column indices
         * never have to go beyond r1-1 for this tile.
         */
        for (long j0 = 0L; j0 < r1; j0 += CB) {
            long j1 = j0 + CB;
            if (j1 > r1) j1 = r1;           /* columns j0 .. j1-1  */

            for (long i = r0; i < r1; ++i) {
                const double *row = L + i * n;
                double s = y[i];
                long jend = i + 1;          /* j <= i              */
                if (jend > j1) jend = j1;   /* and j < j1          */

                for (long j = j0; j < jend; ++j) {
                    s += row[j] * x[j];
                }
                y[i] = s;
            }
        }
    }
}
