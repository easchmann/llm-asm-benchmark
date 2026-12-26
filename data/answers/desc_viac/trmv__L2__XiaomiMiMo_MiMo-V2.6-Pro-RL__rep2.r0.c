/* trmv: y = L * x for an n x n lower-triangular matrix L stored row-major.
 *
 * Memory layout: L[i*n + j] holds element (i, j); only entries with j <= i are
 * meaningful, the rest are arbitrary and must be ignored. x and y are length-n
 * vectors. y is written only, and no two arrays overlap.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* row i: columns 0 .. i are used */
        double s = 0.0;

        for (j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
    }
}
