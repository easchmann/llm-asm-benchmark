/*
 * trmv — lower triangular matrix–vector product, row-major storage.
 *
 *     y[i] = sum_{j=0}^{i} L[i*n + j] * x[j],    0 <= i < n
 *
 * Only the lower triangle of L (j <= i) is read; the values stored above the
 * diagonal are ignored, so they may hold arbitrary data (even NaNs).
 * The three arrays do not overlap (hence the `restrict` qualifiers), and y is
 * written completely — its original contents are never used.
 *
 * Row i of L starts at L + i*n, so the rows are walked with a moving
 * pointer; the inner dot product is a plain reduction over contiguous
 * memory, which lets the compiler auto-vectorise it.
 */

void trmv(long n, const double *restrict L, const double *restrict x,
          double *restrict y)
{
    const double *row = L;   /* L[i][0], advanced by n after every row */

    for (long i = 0; i < n; ++i, row += n) {
        double s = 0.0;

        for (long j = 0; j <= i; ++j)        /* only j <= i is referenced */
            s += row[j] * x[j];

        y[i] = s;
    }
}
