/* gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 * Matrices A and B are n x n, row-major (element (i,j) at index i*n + j).
 * tmp is used as scratch space for A * x.  No two arrays overlap.
 */

void gesummv(long n,
             double alpha,
             double beta,
             const double *restrict A,
             const double *restrict B,
             double *restrict tmp,
             const double *restrict x,
             double *restrict y)
{
    long i, j;

    /* First pass: tmp = A * x */
    for (i = 0; i < n; ++i) {
        const double *restrict arow = A + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += arow[j] * x[j];
        }

        tmp[i] = sum;
    }

    /* Second pass: y = alpha * tmp + beta * (B * x) */
    for (i = 0; i < n; ++i) {
        const double *restrict brow = B + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += brow[j] * x[j];
        }

        y[i] = alpha * tmp[i] + beta * sum;
    }
}
