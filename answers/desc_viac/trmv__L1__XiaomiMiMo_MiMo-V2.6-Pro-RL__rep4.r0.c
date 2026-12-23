/*  trmv():  y = L * x,  L lower-triangular (row-major, n x n).

    Only the entries with j <= i are meaningful; the values stored in the upper
    triangle of the row-major array are never read.

    For every row i the dot product is accumulated in the order
    j = 0, 1, ..., i, so the result is exactly the one given by the
    definition  y[i] = sum_{j=0..i} L[i][j] * x[j] .
*/

void trmv(long n, const double * restrict L, const double * restrict x,
          double * restrict y)
{
    const double * restrict row = L;   /* first used entry of row i */

    for (long i = 0; i < n; ++i) {
        const long m = i + 1;          /* how many entries of this row are used */
        double s = 0.0;
        long j = 0;

        /* Unrolled body.  A single running sum keeps the sequence of
           floating-point operations identical to the plain loop
           j = 0, 1, ..., m-1. */
        for (; j <= m - 4; j += 4) {
            s += row[j]     * x[j];
            s += row[j + 1] * x[j + 1];
            s += row[j + 2] * x[j + 2];
            s += row[j + 3] * x[j + 3];
        }
        for (; j < m; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
        row += n;                      /* advance to the start of row i+1 */
    }
}
