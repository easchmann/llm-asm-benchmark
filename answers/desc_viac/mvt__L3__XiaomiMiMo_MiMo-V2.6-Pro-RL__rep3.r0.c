/*
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *  A is an n x n matrix in row-major order: element (i, j) is A[i*n + j].
 *
 *      x1 += A   * y_1        (x1 is read and written)
 *      x2 += A^T * y_2        (x2 is read and written)
 *
 *  The matrix is walked once, in panels of MVT_ROWS rows and MVT_COLS
 *  columns.  For each panel the work array holds a hot tile of x2:
 *
 *      work <- x2[panel]                       (load)
 *      for every row i in the panel
 *          work <- work + y2[i] * A[i][panel]  (contributes to x2)
 *          x1[i] += dot(A[i][panel], y1[panel])
 *      x2[panel] <- work                       (store)
 *
 *  Row segments of A are streamed contiguously, x2 is touched only
 *  n / MVT_ROWS times, and y_1 / y_2 stay in cache.  The row dot product
 *  uses four independent accumulators so the compiler may vectorise it
 *  while keeping the accumulation order of each chain intact.
 *
 *  None of the arrays overlap (as stated), so `restrict` is correct and
 *  lets the compiler skip alias checks in the inner loops.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    enum { MVT_ROWS = 4, MVT_COLS = 512 };

    double *restrict x1p = x1;
    double *restrict x2p = x2;
    const double *restrict y1p = y_1;
    const double *restrict y2p = y_2;
    const double *restrict ap = A;

    long i0, j0;

    for (i0 = 0; i0 < n; i0 += MVT_ROWS) {
        long i1 = i0 + MVT_ROWS;
        if (i1 > n) i1 = n;

        for (j0 = 0; j0 < n; j0 += MVT_COLS) {
            double work[MVT_COLS];
            long j1 = j0 + MVT_COLS;
            long len, i, k;

            if (j1 > n) j1 = n;
            len = j1 - j0;

            /* load the x2 tile */
            for (k = 0; k < len; ++k)
                work[k] = x2p[j0 + k];

            for (i = i0; i < i1; ++i) {
                const double *restrict row = ap + i * n + j0;
                const double *restrict v1 = y1p + j0;
                double b = y2p[i];
                double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
                long kx;

                /* x2 part: work += y2[i] * row */
                for (kx = 0; kx < len; ++kx)
                    work[kx] += row[kx] * b;

                /* x1 part: x1[i] += dot(row, y_1) */
                kx = 0;
                for (; kx + 3 < len; kx += 4) {
                    s0 += row[kx]     * v1[kx];
                    s1 += row[kx + 1] * v1[kx + 1];
                    s2 += row[kx + 2] * v1[kx + 2];
                    s3 += row[kx + 3] * v1[kx + 3];
                }
                for (; kx < len; ++kx)
                    s0 += row[kx] * v1[kx];

                x1p[i] += (s0 + s1) + (s2 + s3);
            }

            /* store the x2 tile back */
            for (k = 0; k < len; ++k)
                x2p[j0 + k] = work[k];
        }
    }
}
