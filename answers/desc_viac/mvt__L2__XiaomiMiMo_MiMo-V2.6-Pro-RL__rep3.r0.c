/*
 * mvt: matrix-vector products with a transposed matrix.
 *
 *   x1 <- x1 + A   * y_1
 *   x2 <- x2 + A^T * y_2
 *
 * A is an n x n matrix stored row-major: A[i*n + j] is the entry in row i,
 * column j.  x1 and x2 are updated in place (their incoming values are used as
 * the starting point of the accumulation).  None of the arrays overlap.
 *
 * Both products are computed one row of A at a time, so that A is streamed
 * sequentially in memory twice (once per product) instead of being indexed
 * column-by-column in the transposed case.  Each output entry is accumulated
 * in strict index order, starting from its original value.
 */

void mvt(long n, double *x1, double *x2,
         const double *y_1, const double *y_2, const double *A)
{
    /* Restricted aliases: the arrays are guaranteed not to overlap, so the
       compiler may assume that accesses through them are independent and may
       vectorize the loops without alias checks. */
    double *restrict rx1 = x1;
    double *restrict rx2 = x2;
    const double *restrict ry_1 = y_1;
    const double *restrict ry_2 = y_2;
    const double *restrict rA = A;

    long i, j;

    /* x1[i] += sum_j A[i][j] * y_1[j] */
    for (i = 0; i < n; ++i) {
        const double *row = rA + i * n;
        double acc = rx1[i];

        for (j = 0; j < n; ++j) {
            acc += row[j] * ry_1[j];
        }

        rx1[i] = acc;
    }

    /* x2[j] += sum_i A[i][j] * y_2[i]
       (i.e. x2 += A^T * y_2).  For a fixed row i, y_2[i] is a scalar, so the
       whole row updates x2[0..n-1] in increasing address order. */
    for (i = 0; i < n; ++i) {
        const double *row = rA + i * n;
        const double yi = ry_2[i];

        for (j = 0; j < n; ++j) {
            rx2[j] += row[j] * yi;
        }
    }
}
