/*
 * trmv — triangular matrix-vector product
 *
 *   y = L * x
 *
 * L is an n x n matrix stored row-major: element (i, j) lives at L[i*n + j].
 * Only the lower triangle including the diagonal is meaningful (j <= i);
 * whatever is stored above the diagonal is ignored.  x and y are vectors of
 * length n.  y is purely an output: its previous contents are neither read
 * nor preserved.  The three arrays are guaranteed not to overlap.
 *
 * Each output element is accumulated left to right:
 *
 *   y[i] = sum_{j = 0..i} L[i*n + j] * x[j]
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* valid entries: row[0 .. i] */
        double s = 0.0;

        for (j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
    }
}
