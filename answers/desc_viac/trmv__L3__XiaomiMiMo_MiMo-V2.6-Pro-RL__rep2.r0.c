/*
 * trmv -- y = L * x with L lower triangular (n x n, row-major).
 *
 * Storage: element (i, j) of L lives at L[i*n + j].  Only the entries with
 * j <= i belong to the matrix; the strictly upper triangular part of the
 * storage is ignored.
 *
 * y is write-only, so it is safe to overwrite it completely.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        /* Row i of L occupies L[i*n .. i*n+i]; only columns 0..i are used. */
        const double *row = L + i * n;
        double s = 0.0;

        for (j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
    }
}
