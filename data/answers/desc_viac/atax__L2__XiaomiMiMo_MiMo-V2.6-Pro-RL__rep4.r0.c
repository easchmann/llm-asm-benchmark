/* ATAX: y = A^T (A x)
 *
 * Memory layout:  A is m x n, row-major (A[i*n + j]),
 *                 x is length n,
 *                 y is length n (output only, contents initially undefined),
 *                 tmp is length m (scratch).
 *
 * No two arrays overlap, so local "restrict" pointers may be used.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double * restrict Ap = A;
    const double * restrict xp = x;
    double       * restrict tp = tmp;
    double       * restrict yp = y;
    long i, j;

    /* Pass 1: tmp = A * x   (tmp has m elements). */
    for (i = 0; i < m; ++i) {
        const double * row = Ap + i * n;
        double s = 0.0;
        for (j = 0; j < n; ++j) {
            s += row[j] * xp[j];
        }
        tp[i] = s;
    }

    /* y is output only: initialize it before accumulating. */
    for (j = 0; j < n; ++j) {
        yp[j] = 0.0;
    }

    /* Pass 2: y = A^T * tmp   (row-major traversal of A). */
    for (i = 0; i < m; ++i) {
        const double * row = Ap + i * n;
        const double a = tp[i];
        for (j = 0; j < n; ++j) {
            yp[j] += row[j] * a;
        }
    }
}
