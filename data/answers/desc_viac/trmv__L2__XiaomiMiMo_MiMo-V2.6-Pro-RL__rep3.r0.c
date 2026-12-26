/*
 * trmv: y = L * x for a lower triangular n x n matrix L (row-major).
 *
 *   L(i, j) is stored at L[i*n + j], and only entries with j <= i matter.
 *   The entries above the diagonal are ignored.
 *   x, y have n elements; y is written only.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    const long nn = n;

    for (long i = 0; i < nn; ++i) {
        const double *row = L + i * nn;   /* pointer to L(i, 0) */
        double s = 0.0;

        /* only the lower triangle, j = 0 .. i inclusive */
        for (long j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
    }
}
