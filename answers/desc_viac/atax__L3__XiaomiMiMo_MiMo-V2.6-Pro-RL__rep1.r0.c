/*
 * atax:  y = A^T * (A * x)
 *
 * A is an m x n matrix stored row-major (element (i,j) = A[i*n + j]),
 * x and y have n elements, tmp (scratch space) has m elements.
 * No two arrays overlap.  m and n are >= 1.
 */

/* Blocking width (in doubles) used in the second phase. */
#define ATAX_BLOCK 256

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* Phase 1: tmp = A * x  (one contiguous pass over each row of A). */
    for (i = 0; i < m; ++i) {
        const double *row = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; ++j) {
            s += row[j] * x[j];
        }
        tmp[i] = s;
    }

    /* Output vector starts at zero (its previous contents are undefined). */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    /* Phase 2: y = A^T * tmp.
     *
     * The columns are processed in tiles so that a working chunk of y
     * stays in cache while the rows are streamed through.  For each
     * y[jj] the products are still accumulated with i = 0 .. m-1 in
     * exactly the same order as a naive triple loop, so the numerical
     * result is unchanged.
     */
    for (j = 0; j < n; j += ATAX_BLOCK) {
        long jend = j + ATAX_BLOCK;
        long jj;

        if (jend > n) {
            jend = n;
        }

        for (i = 0; i < m; ++i) {
            const double *row = A + i * n;
            double t = tmp[i];

            for (jj = j; jj < jend; ++jj) {
                y[jj] += t * row[jj];
            }
        }
    }
}
