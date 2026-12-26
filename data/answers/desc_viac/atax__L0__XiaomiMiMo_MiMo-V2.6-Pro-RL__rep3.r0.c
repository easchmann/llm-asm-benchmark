/* atax.c -- y = A^T * (A * x)
 *
 * A is an m x n matrix stored row-major (element (i,j) is A[i*n + j]),
 * x and y have n elements, tmp has m elements.
 *
 * Both matrix passes stream A row by row (contiguous memory) so that the
 * stride is 1 and the hardware prefetchers can keep up, while the smaller
 * operand (x, respectively a tile of y) is kept in cache.  The update of y
 * is done in column tiles; rows are still visited in increasing order, so
 * every y[j] is accumulated in exactly the same order as the reference loop.
 */

void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    /* The arrays are known not to overlap; local restrict copies let the
       compiler keep the accumulators in registers and auto-vectorise the
       element-wise update without aliasing checks. */
    const double *restrict a = A;
    const double *restrict xx = x;
    double *restrict yy = y;
    double *restrict tt = tmp;

    const long JB = 2048;          /* 16 KiB: one tile of y stays in L1 */

    long i, j, j0, jend, len;
    double s;
    double *yt;
    const double *arow;

    /* ---- tmp = A * x ------------------------------------------------ */
    for (i = 0; i < m; ++i) {
        arow = a + i * n;
        s = 0.0;
        for (j = 0; j < n; ++j)
            s += arow[j] * xx[j];
        tt[i] = s;
    }

    /* ---- y = 0 ----------------------------------------------------- */
    for (j = 0; j < n; ++j)
        yy[j] = 0.0;

    /* ---- y += A^T * tmp -------------------------------------------- */
    for (j0 = 0; j0 < n; j0 += JB) {
        jend = j0 + JB;
        if (jend > n)
            jend = n;
        len = jend - j0;
        yt = yy + j0;

        for (i = 0; i < m; ++i) {
            arow = a + i * n + j0;
            s = tt[i];
            for (j = 0; j < len; ++j)
                yt[j] += s * arow[j];
        }
    }
}
