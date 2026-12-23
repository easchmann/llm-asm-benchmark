/*
 * trmv.c
 *
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Computes y = L*x where L is an n x n lower triangular matrix stored
 * row-major: element (i,j) is L[i*n + j], and only the entries with
 * j <= i belong to the matrix (everything above the diagonal is ignored).
 *
 * Implementation notes
 * --------------------
 *  * Plain C11 only; no standard headers are required.
 *  * Every row accumulates its products strictly in increasing column
 *    order, i.e. s = 0.0; s += L[i][j]*x[j] for j = 0..i, exactly as the
 *    textbook triple loop does.  The unrolling below changes only the
 *    instruction order, not the order of the additions, so the rounding is
 *    identical to the naive implementation.
 *  * Rows are processed four at a time with four independent accumulators
 *    updated in a single loop:
 *        - the reduction dependency chain is broken (several independent
 *          chains instead of one),
 *        - the rows of L are walked as row-major sequential streams, which
 *          the hardware prefetchers handle well,
 *        - x[j] is loaded once for every four products.
 *    The remaining 0..3 diagonal columns of each row are added afterwards.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    long r, j;

    if (n <= 0) {
        return;
    }

    /* ---- groups of four rows ----------------------------------------- */
    for (r = 0; r + 4 <= n; r += 4) {
        const double *row0 = L + (r    ) * n;
        const double *row1 = L + (r + 1) * n;
        const double *row2 = L + (r + 2) * n;
        const double *row3 = L + (r + 3) * n;

        double s0 = 0.0;
        double s1 = 0.0;
        double s2 = 0.0;
        double s3 = 0.0;

        /* columns 0 .. r, which all four rows have in common */
        for (j = 0; j <= r; ++j) {
            const double xj = x[j];

            s0 += row0[j] * xj;
            s1 += row1[j] * xj;
            s2 += row2[j] * xj;
            s3 += row3[j] * xj;
        }

        /* the remaining (at most three) columns of each row */
        y[r] = s0;

        s1 += row1[r + 1] * x[r + 1];
        y[r + 1] = s1;

        s2 += row2[r + 1] * x[r + 1];
        s2 += row2[r + 2] * x[r + 2];
        y[r + 2] = s2;

        s3 += row3[r + 1] * x[r + 1];
        s3 += row3[r + 2] * x[r + 2];
        s3 += row3[r + 3] * x[r + 3];
        y[r + 3] = s3;
    }

    /* ---- last 0..3 rows ---------------------------------------------- */
    for (; r < n; ++r) {
        const double *row = L + r * n;
        double s = 0.0;

        for (j = 0; j <= r; ++j) {
            s += row[j] * x[j];
        }
        y[r] = s;
    }
}
