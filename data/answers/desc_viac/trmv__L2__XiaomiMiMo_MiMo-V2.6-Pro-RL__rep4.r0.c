/*
 * trmv.c
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = L * x, where L is an n x n lower triangular matrix stored
 * row-major (element (i, j) is at L[i*n + j]) and only the entries with
 * j <= i are used.  Entries above the diagonal are ignored.
 *
 * x and y are vectors of length n, y is output only, and the three arrays
 * do not overlap.
 *
 * Cost: n(n+1)/2 multiply-adds; each inner loop walks L row-wise
 * (contiguous) and x forward from index 0.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *row = L + i * n;   /* L[i][0]            */
        double s = 0.0;

        /* sum over the lower triangle of row i: j = 0 .. i */
        for (j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
    }
}
