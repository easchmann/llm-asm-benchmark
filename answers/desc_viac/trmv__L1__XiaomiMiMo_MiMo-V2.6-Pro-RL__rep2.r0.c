/*
 * trmv.c
 *
 * Triangular matrix-vector product:
 *
 *     y[i] = sum_{j=0..i} L[i*n + j] * x[j],    i = 0 .. n-1
 *
 * L is the n x n matrix stored row-major; only the lower triangle,
 * diagonal included (j <= i), takes part in the product. The values stored
 * above the diagonal (j > i) are ignored.
 *
 * The accumulation for every row is performed in increasing j, exactly as
 * written above, so the arithmetic order is the canonical one.
 *
 * Memory access: each row of L is walked once in contiguous order, x is read
 * with unit stride from the front, and y is written once. The inner loop is
 * split into a by-4 body (independent products, single accumulator) and a
 * remainder loop; this lets the products be scheduled independently while
 * the additions keep their original order.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i;

    if (n <= 0) {
        return;
    }

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* L[i][0] */
        const double *xp  = x;
        const long len    = i + 1;       /* entries 0..i of row i */
        double s = 0.0;
        long j = 0;

        /* Main body: 4 products per step, one live accumulator. */
        for (; j + 4 <= len; j += 4) {
            double p0 = row[j]     * xp[j];
            double p1 = row[j + 1] * xp[j + 1];
            double p2 = row[j + 2] * xp[j + 2];
            double p3 = row[j + 3] * xp[j + 3];

            s = s + p0;
            s = s + p1;
            s = s + p2;
            s = s + p3;
        }

        /* Remainder of the row (j = 0..3 elements). */
        for (; j < len; ++j) {
            s += row[j] * xp[j];
        }

        y[i] = s;
    }
}
