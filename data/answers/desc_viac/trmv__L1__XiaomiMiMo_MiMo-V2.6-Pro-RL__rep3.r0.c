/*
 * trmv: y <- L * x
 *
 * L is an n x n matrix stored row-major (element (i,j) at L[i*n + j]).
 * Only its lower triangle, including the diagonal, is referenced;
 * the strict upper triangle of each row is skipped entirely.
 *
 * For each row i:
 *     y[i] <- sum_{j=0..i} L[i][j] * x[j]
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;
    long row_start = 0;   /* index of L[i][0] for the current row i */

    for (i = 0; i < n; ++i) {
        const double *row = L + row_start;
        double s = 0.0;

        /* j runs only over 0..i, so the strict upper triangle is ignored */
        for (j = 0; j <= i; ++j) {
            s += row[j] * x[j];
        }

        y[i] = s;
        row_start += n;   /* move to the next row without computing i*n */
    }
}
