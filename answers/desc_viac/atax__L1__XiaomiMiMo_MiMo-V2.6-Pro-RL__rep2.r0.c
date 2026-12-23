/* ATAX:  y = A^T * (A * x)
 *
 * A is an m x n matrix in row-major order: element (i, j) is A[i*n + j].
 * x and y hold n elements, tmp holds m elements.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;
    const double *row;
    double s;

    /* y <- 0 */
    for (j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (i = 0, row = A; i < m; ++i, row += n) {
        /* tmp[i] <- sum_j A[i][j] * x[j] */
        s = 0.0;
        for (j = 0; j < n; ++j) {
            s += row[j] * x[j];
        }
        tmp[i] = s;

        /* y[j] <- y[j] + A[i][j] * tmp[i] */
        for (j = 0; j < n; ++j) {
            y[j] += row[j] * s;
        }
    }
}
