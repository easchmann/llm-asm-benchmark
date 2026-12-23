/*
 * ATAX: y = A^T * (A * x)
 *
 * A is m x n, row-major (element (i,j) is A[i*n + j]).
 * x has n elements, y has n elements (output only), tmp has m elements
 * and is used as scratch space for the intermediate vector A*x.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double * restrict rA   = A;
    const double * restrict rx   = x;
    double       * restrict ry   = y;
    double       * restrict rtmp = tmp;

    long i, j;

    /* tmp = A * x  (each row uses contiguous data; x is reused) */
    for (i = 0; i < m; ++i) {
        const double *row = rA + i * n;
        double s = 0.0;
        for (j = 0; j < n; ++j) {
            s += row[j] * rx[j];
        }
        rtmp[i] = s;
    }

    /* y is output only: start from zero */
    for (j = 0; j < n; ++j) {
        ry[j] = 0.0;
    }

    /* y = A^T * tmp  (saxpy over rows: contiguous stream on A and y) */
    for (i = 0; i < m; ++i) {
        const double *row = rA + i * n;
        double t = rtmp[i];
        for (j = 0; j < n; ++j) {
            ry[j] += t * row[j];
        }
    }
}
